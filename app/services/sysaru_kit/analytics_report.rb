# frozen_string_literal: true

module SysaruKit
  # Everything the Analytics tab shows, for one date range.
  #
  # Aggregate numbers only. Persistent Voice room names appear because they
  # are public labels; call rooms (ephemeral) are never named, since their
  # names can carry the people in the call. Nothing here names a member:
  # started_by_id is only ever counted, and stored RTMP URLs are read for
  # their host alone, because the path embeds the stream key.
  #
  # A broadcast row is live while stopped_at is empty and an egress id is
  # set. A row with neither never reached LiveKit (the process died between
  # insert and egress start), so it counts as zero time rather than running
  # forever.
  class AnalyticsReport
    RANGES = [7, 30, 90].freeze

    TOP_ROOMS = 10
    UPCOMING = 5
    ON_TIME_WINDOW = 1.hour

    CLEAN_ENDS = %w[stopped completed].freeze

    # Ingest hosts behind the platforms the Streams tab offers. Anything else
    # is a custom RTMP destination.
    PLATFORM_HOSTS = [
      ["youtube", /(\A|\.)youtube\.com\z/],
      ["facebook", /(\A|\.)facebook\.com\z/],
      ["twitch", /(\A|\.)twitch\.tv\z/],
      ["kick", /\.global-contribute\.live-video\.net\z/],
    ].freeze

    def initialize(days)
      @days = RANGES.include?(days.to_i) ? days.to_i : 30
      @today = Date.current
      @dates = ((@today - (@days - 1))..@today).to_a
      @range_start = @dates.first.in_time_zone
      @now = Time.zone.now
    end

    def call
      {
        days: @days,
        dates: @dates.map(&:iso8601),
        time_zone: Time.zone.tzinfo.name,
        earliest_broadcast: earliest_broadcast,
        glance: glance,
        activity: activity,
        destinations: destinations,
        layouts: layouts,
        rooms: rooms,
        schedules: schedules,
        reliability: reliability,
      }
    end

    private

    # Rows that overlap the range at all, each with its clamped span.
    def overlapping
      @overlapping ||=
        Broadcast
          .where.not(started_at: nil)
          .where("started_at < ?", @now)
          .where("stopped_at IS NULL OR stopped_at > ?", @range_start)
          .pluck(:id, :room_id, :started_at, :stopped_at, :egress_id, :end_reason, :layout, :started_by_id, :rtmp_urls_json)
          .map do |id, room_id, started_at, stopped_at, egress_id, end_reason, layout, started_by_id, urls_json|
            ends_at = stopped_at || (egress_id.present? ? @now : started_at)
            {
              id: id,
              room_id: room_id,
              started_at: started_at,
              ends_at: ends_at,
              live: stopped_at.nil? && egress_id.present?,
              reached_egress: egress_id.present?,
              end_reason: end_reason,
              layout: layout,
              started_by_id: started_by_id,
              urls_json: urls_json,
              in_range: started_at >= @range_start,
              seconds: clamp_seconds(started_at, ends_at, @range_start, @now),
            }
          end
    end

    # Broadcasts that started inside the range. Counts use these; hours use
    # every overlapping row so a broadcast that crossed into the range still
    # contributes the part that fell inside it.
    def started
      @started ||= overlapping.select { |b| b[:in_range] }
    end

    def clamp_seconds(from, to, lower, upper)
      [[to, upper].min - [from, lower].max, 0].max.to_f
    end

    def hours(seconds)
      (seconds / 3600.0).round(1)
    end

    def failed?(row)
      row[:end_reason].present? && !CLEAN_ENDS.include?(row[:end_reason])
    end

    def ended
      started.reject { |b| b[:end_reason].nil? }
    end

    def earliest_broadcast
      Broadcast.minimum(:started_at)&.in_time_zone&.to_date&.iso8601
    end

    def glance
      ended_count = ended.size
      failed_count = ended.count { |b| failed?(b) }

      {
        broadcasts: started.size,
        hours_live: hours(overlapping.sum { |b| b[:seconds] }),
        live_now: Broadcast.live.count,
        failure_percent: ended_count > 0 ? ((failed_count * 100.0) / ended_count).round : nil,
        failed: failed_count,
        ended: ended_count,
      }
    end

    def activity
      broadcasts_series = Array.new(@dates.size, 0)
      seconds_series = Array.new(@dates.size, 0.0)

      started.each do |b|
        index = (b[:started_at].in_time_zone.to_date - @dates.first).to_i
        broadcasts_series[index] += 1 if index.between?(0, @dates.size - 1)
      end

      # A broadcast that crosses midnight counts toward both days.
      @dates.each_with_index do |date, i|
        day_start = date.in_time_zone
        day_end = [(date + 1).in_time_zone, @now].min
        overlapping.each do |b|
          seconds_series[i] += clamp_seconds(b[:started_at], b[:ends_at], day_start, day_end)
        end
      end

      lengths = started.select { |b| b[:reached_egress] && !b[:live] }.map { |b| b[:ends_at] - b[:started_at] }

      {
        broadcasts_series: broadcasts_series,
        hours_series: seconds_series.map { |s| (s / 3600.0).round(2) },
        average_minutes: lengths.any? ? (lengths.sum / lengths.size / 60.0).round : nil,
        longest_minutes: lengths.any? ? (lengths.max / 60.0).round : nil,
        rooms_used: started.map { |b| b[:room_id] }.uniq.size,
        hosts: started.map { |b| b[:started_by_id] }.compact.uniq.size,
      }
    end

    def platform_for(url)
      host = url.to_s[%r{\Artmps?://([^/:?]+)}i, 1].to_s.downcase
      PLATFORM_HOSTS.each { |name, pattern| return name if host.match?(pattern) }
      "custom"
    end

    def platforms_for(row)
      urls = JSON.parse(row[:urls_json].presence || "[]")
      Array(urls).map { |u| platform_for(u) }.uniq
    rescue JSON::ParserError
      []
    end

    # One broadcast can push to several destinations at once, so a broadcast
    # counts once toward every platform it reached.
    def destinations
      counts = Hash.new(0)
      seconds = Hash.new(0.0)
      multi = 0

      overlapping.each do |b|
        platforms = platforms_for(b)
        multi += 1 if b[:in_range] && platforms.size > 1
        platforms.each do |platform|
          counts[platform] += 1 if b[:in_range]
          seconds[platform] += b[:seconds]
        end
      end

      rows =
        (counts.keys | seconds.keys)
          .map { |platform| { platform: platform, broadcasts: counts[platform], hours: hours(seconds[platform]) } }
          .reject { |r| r[:broadcasts].zero? && r[:hours].zero? }
          .sort_by { |r| [-r[:broadcasts], -r[:hours]] }

      { rows: rows, multi_destination: multi }
    end

    def layouts
      Broadcast::LAYOUTS.index_with { |layout| started.count { |b| b[:layout] == layout } }
    end

    def rooms
      by_room = overlapping.group_by { |b| b[:room_id] }
      return [] if by_room.empty?

      known = ::Voice::Room.where(id: by_room.keys).pluck(:id, :name, :ephemeral).to_h { |id, name, eph| [id, [name, eph]] }

      by_room
        .map do |room_id, rows|
          name, ephemeral = known[room_id]
          in_range = rows.select { |b| b[:in_range] }
          {
            name: ephemeral ? "Call room" : (name || "Deleted room"),
            unnamed: name.nil? || ephemeral,
            broadcasts: in_range.size,
            hours: hours(rows.sum { |b| b[:seconds] }),
            failed: in_range.count { |b| failed?(b) },
            live: rows.any? { |b| b[:live] },
          }
        end
        .sort_by { |r| [-r[:hours], -r[:broadcasts]] }
        .first(TOP_ROOMS)
    end

    # sk_schedules keeps one planned start per room and a new plan replaces
    # the old one, so past plans here are only the latest per room.
    def schedules
      past = Schedule.where(starts_at: @range_start..@now).pluck(:room_id, :starts_at)
      on_time =
        past.count do |room_id, starts_at|
          Broadcast.where(room_id: room_id, started_at: (starts_at - ON_TIME_WINDOW)..(starts_at + ON_TIME_WINDOW)).where.not(egress_id: nil).exists?
        end

      upcoming_scope = Schedule.where("starts_at > ?", @now)
      upcoming_rows = upcoming_scope.order(:starts_at).limit(UPCOMING).pluck(:room_id, :starts_at)
      names = ::Voice::Room.where(id: upcoming_rows.map(&:first)).pluck(:id, :name, :ephemeral).to_h { |id, name, eph| [id, eph ? "Call room" : name] }

      {
        planned: past.size,
        on_time: on_time,
        on_time_percent: past.any? ? ((on_time * 100.0) / past.size).round : nil,
        upcoming: upcoming_scope.count,
        next:
          upcoming_rows.map do |room_id, starts_at|
            { name: names[room_id] || "Deleted room", starts_at: starts_at.iso8601 }
          end,
      }
    end

    def reliability
      reasons = Hash.new(0)
      started.each { |b| reasons[b[:live] ? "live" : (b[:end_reason] || "unknown")] += 1 }

      failed_ids = started.select { |b| failed?(b) }.map { |b| b[:id] }
      errors =
        Broadcast
          .where(id: failed_ids)
          .where.not(error: [nil, ""])
          .pluck(:error)
          .map { |e| redact(e) }
          .tally
          .max_by { |_, n| n }

      {
        failed: failed_ids.size,
        start_failures: started.count { |b| !b[:reached_egress] && b[:end_reason] == "failed" },
        reasons: reasons,
        top_error: errors && { message: errors[0], count: errors[1] },
      }
    end

    # Egress errors can quote the destination URL, and with it the stream
    # key. URLs and LiveKit ids are replaced so equal failures group together
    # and nothing secret reaches the page.
    def redact(message)
      message
        .to_s
        .gsub(%r{[a-z][a-z0-9+.-]*://\S+}i, "[destination]")
        .gsub(/\b[A-Z]{2}_[A-Za-z0-9]{6,}\b/, "[id]")
        .squish
        .truncate(200)
    end
  end
end

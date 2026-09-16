# frozen_string_literal: true

module SysaruKit
  # Builds the bundle behind the Support tab's "Copy Report" button.
  #
  # Named SupportReport rather than Diagnostics because sysaru-kit already
  # has a SysaruKit::Diagnostics service for LiveKit connection probes, and
  # all four plugins carry the same file.
  #
  # The point is that a support ticket can be answered without anyone reaching
  # into the forum. An admin presses one button, pastes the result, and it
  # carries what would otherwise be asked for over several round trips.
  #
  # Two rules govern what may go in, and both are load bearing:
  #
  # 1. No secret ever leaves. A setting marked `secret: true`, or merely named
  #    like one, reports whether it is set and how long it is, never its value.
  #    The report is pasted into tickets and email, so treat it as public.
  # 2. No request data. Logster entries carry an `env` with parameters, IP
  #    addresses and usernames in it; only the class, message and backtrace are
  #    taken. A forum owner is trusting a third party plugin here, and a report
  #    that quietly collected member data would deserve to end that trust.
  module SupportReport
    PLUGIN_NAMES = %w[sysaru-app sysaru-kit sysaru-vox sysaru-web].freeze
    SETTING_PREFIX = "sysaru_kit_"
    TABLES = %w[
      sk_broadcasts
      sk_configs
      sk_schedules
      sk_stream_destinations
    ].freeze
    # Sidekiq stores the job class in the payload. Matching on the name covers
    # both the wrapper and the job itself without depending on which.
    JOB_MATCH = %w[SysaruKit Jobs::SysaruKit].freeze
    ERROR_MATCH = ["SysaruKit", "sysaru-kit", "sysaru_kit"].freeze
    # A name that looks like a credential is masked even when the setting was
    # never flagged secret, because the flag is easy to forget on a new one.
    SECRET_NAME = /token|secret|key|password|pass\b/i
    ERROR_LIMIT = 20
    BACKTRACE_LIMIT = 8
    # Bounded so a forum with a huge dead set cannot make this request hang.
    JOB_SCAN_LIMIT = 2000

    def self.report
      {
        generated_at: Time.zone.now.iso8601,
        site: site,
        plugins: plugins,
        settings: settings,
        tables: tables,
        jobs: jobs,
        recent_errors: recent_errors,
      }
    end

    def self.site
      {
        url: Discourse.base_url,
        discourse_version: Discourse::VERSION::STRING,
        ruby_version: RUBY_VERSION,
        rails_version: Rails.version,
        multisite: Rails.configuration.multisite,
      }
    rescue StandardError => e
      { error: describe(e) }
    end

    # Every Sysaru plugin, not just this one, because a report about the app
    # is usually really a report about how the four interact.
    def self.plugins
      Discourse
        .plugins
        .select { |p| PLUGIN_NAMES.include?(p.metadata.name) }
        .map do |p|
          {
            name: p.metadata.name,
            version: p.metadata.version,
            enabled: (p.enabled? rescue nil),
          }
        end
    rescue StandardError => e
      { error: describe(e) }
    end

    def self.settings
      SiteSetting
        .all_settings(include_hidden: true)
        .select { |s| s[:setting].to_s.start_with?(SETTING_PREFIX) }
        .each_with_object({}) do |s, out|
          name = s[:setting].to_s
          out[name] = if s[:secret] || name.match?(SECRET_NAME)
            mask(s[:value])
          else
            s[:value]
          end
        end
    rescue StandardError => e
      { error: describe(e) }
    end

    # Enough to say "it is configured" and to tell two values apart by length,
    # which is all a support conversation needs.
    def self.mask(value)
      return "(blank)" if value.nil? || value.to_s.empty?
      "(set, #{value.to_s.length} characters)"
    end

    def self.tables
      TABLES.each_with_object({}) do |table, out|
        out[table] = if ActiveRecord::Base.connection.table_exists?(table)
          DB.query_single("SELECT COUNT(*) FROM #{table}").first
        else
          "(missing)"
        end
      rescue StandardError => e
        out[table] = describe(e)
      end
    end

    # A job sitting in dead or retry is the usual reason a background feature
    # "just stopped", and it is invisible from the plugin's own pages.
    def self.jobs
      require "sidekiq/api"
      {
        dead: count_jobs(Sidekiq::DeadSet.new),
        retry: count_jobs(Sidekiq::RetrySet.new),
      }
    rescue StandardError => e
      { error: describe(e) }
    end

    def self.count_jobs(set)
      scanned = 0
      set.each_with_object(Hash.new(0)) do |job, out|
        break out if (scanned += 1) > JOB_SCAN_LIMIT
        raw = job.item.to_s
        next unless JOB_MATCH.any? { |m| raw.include?(m) }
        out[job.display_class.to_s] += 1
      end
    rescue StandardError => e
      { error: describe(e) }
    end

    # Warnings and errors only, and only ones that name this plugin. `env` is
    # deliberately never read: see the note at the top of this file.
    def self.recent_errors
      Logster
        .store
        .latest(limit: 500, severity: [Logger::WARN, Logger::ERROR, Logger::FATAL])
        .select { |m| mentions_plugin?(m) }
        .last(ERROR_LIMIT)
        .map do |m|
          {
            at: (Time.zone.at(m.timestamp / 1000).iso8601 rescue nil),
            severity: m.severity,
            count: m.count,
            message: m.message.to_s.lines.first(5).join.strip,
            backtrace: trim_backtrace(m.backtrace),
          }
        end
    rescue StandardError => e
      [{ error: describe(e) }]
    end

    # Plugin frames first. A raw backtrace is nearly all framework, and the
    # handful of lines that name this plugin are the only ones worth pasting
    # into a ticket.
    def self.trim_backtrace(backtrace)
      lines = backtrace.to_s.lines.map(&:strip).reject(&:empty?)
      ours, theirs = lines.partition { |l| l.include?("plugins/sysaru") }
      (ours + theirs).first(BACKTRACE_LIMIT)
    end

    def self.mentions_plugin?(message)
      haystack = "#{message.message} #{message.backtrace}"
      ERROR_MATCH.any? { |m| haystack.include?(m) }
    end

    def self.describe(e)
      "(#{e.class}: #{e.message})"
    end
  end
end

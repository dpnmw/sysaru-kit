# frozen_string_literal: true

module SysaruKit
  # Admin streams tab. Room-level destinations are stored per platform as
  # { enabled, url } in the plugin store and are NEVER serialized back; the
  # client only learns which platforms have a saved key.
  class StreamsController < ::Admin::AdminController
    requires_plugin SysaruKit::PLUGIN_NAME

    before_action :ensure_voice!
    before_action :load_room, except: %i[index probe]

    def index
      rooms = ::Voice::Room.persistent.order(:name)
      live_by_room = Broadcast.live.index_by(&:room_id)
      schedules = Schedule.where(room_id: rooms.map(&:id)).index_by(&:room_id)
      recent = Broadcast.recent.where(room_id: rooms.map(&:id)).limit(200).group_by(&:room_id)

      render json: {
               voice: true,
               voice_enabled: SysaruKit.voice_enabled?,
               configured: SysaruKit.livekit_configured?,
               room_policy: SiteSetting.voice_livekit_room_policy,
               max_concurrent: SiteSetting.sysaru_kit_max_concurrent_streams,
               live_count: live_by_room.size,
               rooms:
                 rooms.map do |room|
                   b = live_by_room[room.id]
                   saved = saved_settings(room.id)
                   history = (recent[room.id] || []).reject(&:live?).first(5)
                   {
                     id: room.id,
                     name: room.name,
                     slug: room.slug,
                     room_type: room.room_type_name,
                     participants: Roster.participant_count(room),
                     recording: Roster.recording?(room),
                     live: b.present?,
                     layout: b&.layout,
                     started_at: b&.started_at,
                     started_by: b&.started_by&.username,
                     saved_layout: saved["layout"],
                     encode: encode_for(saved),
                     destinations: destination_presence(saved),
                     scheduled_at: schedules[room.id]&.starts_at&.iso8601,
                     transport: LivekitEligibility.pinned_transport(room),
                     livekit_enabled: room.livekit_enabled,
                     broadcastable: LivekitEligibility.broadcastable?(room),
                     history:
                       history.map do |h|
                         {
                           started_at: h.started_at,
                           stopped_at: h.stopped_at,
                           duration_seconds: h.duration_seconds,
                           layout: h.layout,
                           end_reason: h.end_reason,
                           error: h.error,
                           started_by: h.started_by&.username,
                         }
                       end,
                   }
                 end,
             }
    end

    # Overview diagnostic: can this forum reach the SFU and its egress?
    def probe
      render json: Diagnostics.probe
    end

    def schedule
      starts_at = Time.zone.parse(params[:starts_at].to_s)
      if starts_at.nil?
        return(
          render json: {
                   error: I18n.t("sysaru_kit.stream.bad_schedule"),
                 },
                 status: :unprocessable_entity
        )
      end

      LivekitEligibility.ensure!(@room, current_user)

      record = Schedule.find_or_initialize_by(room_id: @room.id)
      record.starts_at = starts_at
      record.save!
      render json: { room_id: @room.id, scheduled_at: record.starts_at.iso8601 }
    end

    def unschedule
      Schedule.where(room_id: @room.id).delete_all
      render json: { room_id: @room.id, scheduled_at: nil }
    end

    # Persist destinations + layout WITHOUT going live. A destination row
    # with a blank key keeps the saved URL, so an admin can toggle a
    # platform on or off without retyping the key.
    def save_settings
      saved = saved_settings(@room.id)
      destinations = merge_destinations(saved["destinations"] || {}, params[:destinations])
      layout = Broadcast::LAYOUTS.include?(params[:layout]) ? params[:layout] : "speaker"
      encode = normalize_encode(params[:encode], layout, saved["encode"])

      PluginStore.set(
        SysaruKit::PLUGIN_NAME,
        settings_key(@room.id),
        { "destinations" => destinations, "layout" => layout, "encode" => encode },
      )
      render json: {
               room_id: @room.id,
               layout: layout,
               encode: encode,
               destinations: destination_presence("destinations" => destinations),
             }
    end

    def start
      saved = saved_settings(@room.id)
      destinations = merge_destinations(saved["destinations"] || {}, params[:destinations])
      layout = params[:layout].presence || saved["layout"]
      encode = normalize_encode(params[:encode], layout, saved["encode"])

      broadcast =
        BroadcastManager.start!(
          @room,
          urls: enabled_urls(destinations),
          layout: layout,
          actor: current_user,
          encode: encode,
        )

      # Whatever was used to go live becomes the saved preset.
      PluginStore.set(
        SysaruKit::PLUGIN_NAME,
        settings_key(@room.id),
        { "destinations" => destinations, "layout" => broadcast.layout, "encode" => encode },
      )

      render json: { stream: broadcast.as_status_json }
    rescue BroadcastManager::Error => e
      render json: { error: e.message }, status: e.status
    end

    def stop
      broadcast = BroadcastManager.stop!(@room)
      render json: { stream: broadcast.as_status_json }
    rescue BroadcastManager::Error => e
      render json: { error: e.message }, status: e.status
    end

    def layout
      broadcast = BroadcastManager.change_layout!(@room, params[:layout])
      render json: { stream: broadcast.as_status_json }
    rescue BroadcastManager::Error => e
      render json: { error: e.message }, status: e.status
    end

    private

    def ensure_voice!
      raise Discourse::NotFound unless SysaruKit.voice?
    end

    def load_room
      @room = ::Voice::Room.find(params[:room_id])
    end

    # destinations param: [{ platform, enabled, stream_key?, url? }]
    def merge_destinations(existing, raw)
      result = existing.dup
      SysaruKit.param_list(raw).each do |entry|
        platform = entry[:platform].to_s
        next unless StreamDestination::PLATFORMS.include?(platform)

        current = result[platform] || {}
        url = StreamDestination.resolve_url(platform, key: entry[:stream_key], url: entry[:url])
        url ||= current["url"] if entry[:stream_key].blank? && entry[:url].blank?
        enabled = ActiveModel::Type::Boolean.new.cast(entry[:enabled])

        if url.blank? && ActiveModel::Type::Boolean.new.cast(entry[:remove])
          result.delete(platform)
          next
        end

        result[platform] = { "enabled" => enabled != false && url.present?, "url" => url.to_s }
      end
      result
    end

    ENCODE_KEYS = %w[width height framerate video_bitrate audio_bitrate].freeze

    # Per-stream quality. Stored values win, then the submitted ones, then
    # the global defaults for the layout's orientation. Every value is
    # clamped on write so a stored value can never escape the bounds.
    def normalize_encode(input, layout, stored)
      input = input.respond_to?(:to_unsafe_h) ? input.to_unsafe_h : (input || {})
      input = input.to_h.transform_keys(&:to_s)
      stored = (stored || {}).to_h.transform_keys(&:to_s)
      defaults = EgressClient.encoding_options(layout)
      map = { "width" => :width, "height" => :height, "framerate" => :framerate,
              "video_bitrate" => :videoBitrate, "audio_bitrate" => :audioBitrate }

      ENCODE_KEYS.each_with_object({}) do |key, result|
        raw = input.key?(key) ? input[key] : stored[key]
        value = Integer(raw.to_s, exception: false) || defaults[map[key]]
        range = EgressClient::ENCODE_LIMITS[key.to_sym]
        result[key] = value.clamp(range.min, range.max)
      end
    end

    def encode_for(saved)
      layout = saved["layout"].presence || "speaker"
      normalize_encode({}, layout, saved["encode"])
    end

    def enabled_urls(destinations)
      destinations.values.select { |d| d["enabled"] && d["url"].present? }.map { |d| d["url"] }
    end

    def destination_presence(saved)
      (saved["destinations"] || {}).map do |platform, d|
        { platform: platform, enabled: d["enabled"] == true, saved: d["url"].present? }
      end
    end

    def settings_key(room_id)
      "stream_settings_#{room_id}"
    end

    def saved_settings(room_id)
      PluginStore.get(SysaruKit::PLUGIN_NAME, settings_key(room_id)) || {}
    end
  end
end

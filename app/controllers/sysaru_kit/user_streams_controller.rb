# frozen_string_literal: true

module SysaruKit
  # Group-gated Go Live, the user-facing counterpart to the admin streams
  # tab and the endpoint the native app's Go Live sheet talks to. Membership
  # in sysaru_kit_go_live_allowed_groups grants the right to broadcast a
  # room the user is PRESENT in, to their OWN destinations (per-user saved
  # URLs, write-only). Room-level destinations stay admin-only.
  class UserStreamsController < ::ApplicationController
    requires_plugin SysaruKit::PLUGIN_NAME

    before_action :ensure_logged_in
    before_action :ensure_voice!
    before_action :load_room

    def show
      guardian.ensure_can_join_voice_room!(@room)
      render json: stream_payload
    end

    def create
      guardian.ensure_can_join_voice_room!(@room)
      return render_not_allowed unless can_go_live?

      unless Roster.present?(@room, current_user)
        return(
          render json: {
                   error: I18n.t("sysaru_kit.stream.requires_presence"),
                 },
                 status: :forbidden
        )
      end

      urls = resolve_destinations!
      broadcast =
        BroadcastManager.start!(@room, urls: urls, layout: params[:layout], actor: current_user)

      render json: { stream: broadcast.as_status_json }
    rescue BroadcastManager::Error => e
      render json: { error: e.message }, status: e.status
    end

    def destroy
      broadcast = BroadcastManager.live_for(@room.id)
      unless broadcast
        return render json: { error: I18n.t("sysaru_kit.stream.not_live") }, status: :conflict
      end

      # Your own stream, or moderation authority over the room.
      unless broadcast.started_by_id == current_user.id || can_manage_room? || current_user.staff?
        return render_not_allowed
      end

      broadcast = BroadcastManager.stop!(@room)
      render json: { stream: broadcast.as_status_json }
    rescue BroadcastManager::Error => e
      render json: { error: e.message }, status: e.status
    end

    private

    def stream_payload
      broadcast = BroadcastManager.live_for(@room.id)
      saved = StreamDestination.where(user_id: current_user.id, room_id: @room.id).order(:platform)

      {
        can_go_live: can_go_live?,
        live: broadcast.present?,
        layout: broadcast&.layout,
        started_at: broadcast&.started_at,
        started_by_self: broadcast&.started_by_id == current_user.id,
        can_stop: broadcast.present? &&
          (broadcast.started_by_id == current_user.id || can_manage_room? || current_user.staff?),
        # Presence only: raw URLs (they embed stream keys) never leave the
        # server after first entry.
        destinations: saved.map { |d| { platform: d.platform, saved: true } },
        platforms: StreamDestination::PLATFORMS,
        layouts: Broadcast::LAYOUTS,
        busy: BroadcastManager.at_capacity? && broadcast.nil?,
        broadcastable: LivekitEligibility.broadcastable?(@room),
        transport: LivekitEligibility.pinned_transport(@room),
        scheduled_at: Schedule.find_by(room_id: @room.id)&.starts_at,
      }
    end

    def can_go_live?
      current_user.in_any_groups?(SiteSetting.sysaru_kit_go_live_allowed_groups_map)
    end

    def can_manage_room?
      guardian.can_manage_voice_room?(@room)
    rescue StandardError
      false
    end

    # destinations: [{ platform, stream_key?, url?, use_saved? }]
    # Well-known platforms take a bare key (URL assembled server side);
    # custom takes a full rtmp(s) URL. use_saved replays the caller's saved
    # destination without the key ever round-tripping to the device. Every
    # newly supplied destination is upserted for one-tap reuse next time.
    def resolve_destinations!
      SysaruKit
        .param_list(params[:destinations])
        .first(SiteSetting.sysaru_kit_max_destinations)
        .filter_map do |entry|
          platform = entry[:platform].to_s
          next unless StreamDestination::PLATFORMS.include?(platform)

          next saved_url(platform) if ActiveModel::Type::Boolean.new.cast(entry[:use_saved])

          url = StreamDestination.resolve_url(platform, key: entry[:stream_key], url: entry[:url])
          next unless url

          StreamDestination
            .find_or_initialize_by(user_id: current_user.id, room_id: @room.id, platform: platform)
            .update(rtmp_url: url)
          url
        end
        .uniq
    end

    def saved_url(platform)
      StreamDestination.find_by(user_id: current_user.id, room_id: @room.id, platform: platform)&.rtmp_url
    end

    def render_not_allowed
      render json: { error: I18n.t("sysaru_kit.stream.not_allowed") }, status: :forbidden
    end

    def ensure_voice!
      raise Discourse::NotFound unless SysaruKit.voice_enabled?
    end

    def load_room
      @room = ::Voice::Room.find(params[:room_id])
    end
  end
end

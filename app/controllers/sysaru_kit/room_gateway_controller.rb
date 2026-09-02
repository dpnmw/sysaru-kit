# frozen_string_literal: true

module SysaruKit
  # Consolidated voice endpoints for the Sysaru app: Kit acting as the app's
  # gateway to the Discourse Voice stack, composing Voice's own service
  # objects (never reimplementing its rules) so upstream churn is absorbed
  # here by a server deploy instead of an app release. This is the bridge
  # sysaru-mic provided on top of resenha, rebuilt on Voice.
  #
  #   config   — what this forum offers, in one anonymous-safe request.
  #   snapshot — room (incl. roster) + Go Live stream status in ONE request,
  #              replacing the room screen's fetch cluster.
  #   beat     — heartbeat that RETURNS the roster: presence keepalive and
  #              state reconciliation in one request per interval, the
  #              minimum possible footprint on rate-limited forums.
  #
  # The beat mirrors Voice's rooms#heartbeat semantics exactly (recently-left
  # tombstone, participant session requirement, idle state, chat touch,
  # roster republish, user status). Re-check that action on every Voice
  # sync; drift here shows up as presence bugs.
  class RoomGatewayController < ::ApplicationController
    requires_plugin SysaruKit::PLUGIN_NAME

    before_action :ensure_logged_in, except: [:config]
    before_action :ensure_voice!, except: [:config]
    before_action :load_room, except: [:config]

    skip_before_action :check_xhr, only: [:config]

    def config
      render json: {
               installed: true,
               enabled: SysaruKit.enabled?,
               voice: SysaruKit.voice_enabled?,
               voice_rooms: SysaruKit.voice_rooms_ready?,
               livekit: SysaruKit.livekit_configured?,
               room_policy: SiteSetting.respond_to?(:voice_livekit_room_policy) ? SiteSetting.voice_livekit_room_policy : nil,
               hide_web_sidebar: SiteSetting.sysaru_kit_hide_voice_sidebar,
               layouts: Broadcast::LAYOUTS,
               platforms: StreamDestination::PLATFORMS,
               live_room_ids: (SysaruKit.enabled? ? Broadcast.live.pluck(:room_id) : []),
             }
    end

    def snapshot
      guardian.ensure_can_join_voice_room!(@room)

      broadcast = BroadcastManager.live_for(@room.id)
      saved = StreamDestination.where(user_id: current_user.id, room_id: @room.id).order(:platform)

      render json: {
               room: ::Voice::RoomSerializer.new(@room, scope: guardian, root: false).as_json,
               participants: Roster.full(@room, guardian),
               recording: ::Voice::RecordingManager.status(@room.id),
               stream: {
                 can_go_live: can_go_live?,
                 live: broadcast.present?,
                 layout: broadcast&.layout,
                 started_at: broadcast&.started_at,
                 started_by_self: broadcast&.started_by_id == current_user.id,
                 destinations: saved.map { |d| { platform: d.platform, saved: true } },
                 busy: BroadcastManager.at_capacity? && broadcast.nil?,
                 broadcastable: LivekitEligibility.broadcastable?(@room),
                 scheduled_at: Schedule.find_by(room_id: @room.id)&.starts_at,
               },
             }
    end

    def beat
      guardian.ensure_can_join_voice_room!(@room)

      tracker = ::Voice::ParticipantTracker

      # A beat already in flight when the user left (or was kicked) must not
      # resurrect their presence; only join re-establishes it.
      unless tracker.recently_left?(@room.id, current_user.id)
        unless tracker.valid_participant_session?(
                 @room.id,
                 current_user.id,
                 params[:participant_session_id],
               )
          RateLimiter.new(current_user, "voice-session-denied", 30, 1.minute).performed!
          return(
            render json: {
                     error: "participant_session_required",
                     participants: Roster.full(@room, guardian),
                   },
                   status: :forbidden
          )
        end

        tracker.add(@room.id, current_user.id)
        tracker.refresh_participant_session(@room.id, current_user.id)

        metadata = tracker.get_metadata(@room.id, current_user.id)
        metadata[:last_heartbeat_at] = Time.now.to_f
        if params.key?(:idle_state)
          idle_state = params[:idle_state].to_s
          metadata[:idle_state] = idle_state if %w[active idle afk].include?(idle_state)
        end
        tracker.update_metadata(@room.id, current_user.id, metadata)
        tracker.refresh_transport_pin(@room.id)

        ::Voice::ChatSession.touch!(@room)
        ::Voice::RoomBroadcaster.publish_participants_if_changed(@room)

        if !metadata[:skip_status] && ::Voice::UserStatusManager.voice_status_active?(current_user)
          if metadata[:idle_state] == "afk"
            ::Voice::UserStatusManager.set_afk_status(current_user, @room)
          else
            ::Voice::UserStatusManager.set_voice_status(current_user, @room)
          end
        end
      end

      render json: {
               participants: Roster.full(@room, guardian),
               recording: ::Voice::RecordingManager.status(@room.id),
               streaming: BroadcastManager.streaming?(@room.id),
             }
    end

    private

    def can_go_live?
      current_user.in_any_groups?(SiteSetting.sysaru_kit_go_live_allowed_groups_map)
    end

    def ensure_voice!
      raise Discourse::NotFound unless SysaruKit.voice_enabled?
    end

    def load_room
      @room = ::Voice::Room.find(params[:room_id])
    end
  end
end

# frozen_string_literal: true

module SysaruKit
  # A broadcast can only capture a LiveKit room; a mesh (P2P) call never
  # reaches the egress. Shared by the admin streams controller and the user
  # go-live endpoint so both flip the same knobs: a "disabled" Voice room
  # policy is raised to per_room, and the target room is marked
  # livekit_enabled unless the policy already covers all rooms.
  #
  # This affects FUTURE sessions only. A session already pinned to mesh
  # keeps its pin until everyone leaves; `pinned_to_mesh?` is what the UI
  # uses to warn about that.
  module LivekitEligibility
    def self.ensure!(room, actor)
      if SiteSetting.voice_livekit_room_policy == "disabled"
        SiteSetting.set_and_log(:voice_livekit_room_policy, "per_room", actor)
      end
      if room.respond_to?(:livekit_enabled) && !room.livekit_enabled &&
           SiteSetting.voice_livekit_room_policy != "all_rooms"
        room.update(livekit_enabled: true)
      end
    rescue StandardError => e
      Rails.logger.warn("[sysaru-kit] could not enforce LiveKit eligibility: #{e.message}")
    end

    def self.pinned_transport(room)
      ::Voice::ParticipantTracker.pinned_transport(room.id)
    rescue StandardError
      nil
    end

    def self.pinned_to_mesh?(room)
      pinned_transport(room) == "mesh"
    end

    # True when the live or next session of this room will run on LiveKit.
    def self.broadcastable?(room)
      pin = pinned_transport(room)
      return pin == "livekit" if pin.present?

      ::Voice::Livekit.available_for?(room)
    end
  end
end

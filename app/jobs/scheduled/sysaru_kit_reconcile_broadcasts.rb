# frozen_string_literal: true

module Jobs
  # Backstop for the webhook path: a crashed egress box, a missed
  # egress_ended, or an SFU room deleted from under the broadcast (Voice
  # deletes empty LiveKit rooms within a minute) must not leave a room
  # reading ON AIR forever, which would also block the next Go Live.
  class SysaruKitReconcileBroadcasts < ::Jobs::Scheduled
    every 3.minutes

    def execute(_args)
      return unless SiteSetting.sysaru_kit_enabled
      return unless SysaruKit.voice? && SysaruKit.livekit_configured?
      return unless SysaruKit::Broadcast.live.exists?

      SysaruKit::BroadcastManager.reconcile!
    end
  end
end

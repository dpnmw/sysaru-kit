# frozen_string_literal: true

module SysaruKit
  # Live already receives and verifies the webhooks at
  # /live/livekit/webhook and dispatches egress_ended to its
  # RecordingManager, which ignores egress ids it does not own. Prepending
  # here lets Kit see the same verified event after Live has handled it, so
  # Kit never re-implements signature verification.
  module WebhookExtension
    private

    def egress_ended(event)
      super
    ensure
      begin
        egress_info = event["egress_info"] || event["egressInfo"]
        SysaruKit::BroadcastManager.handle_egress_ended(egress_info) if egress_info
      rescue => e
        Rails.logger.warn("[sysaru-kit] egress_ended handling failed: #{e.class} #{e.message}")
      end
    end
  end
end

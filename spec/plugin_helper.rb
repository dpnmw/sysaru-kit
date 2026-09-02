# frozen_string_literal: true

# Shared setup: Voice on, LiveKit configured, Kit on. Every spec that
# touches a room or the egress needs exactly this.
module SysaruKitSpecHelper
  def enable_sysaru_kit!
    SiteSetting.voice_enabled = true
    SiteSetting.voice_livekit_url = "wss://livekit.example.com"
    SiteSetting.voice_livekit_api_key = "APIkey"
    SiteSetting.voice_livekit_api_secret = "secret-secret-secret-secret-secret"
    SiteSetting.voice_livekit_room_policy = "all_rooms"
    SiteSetting.sysaru_kit_enabled = true
  end

  def stub_egress(method, body: { egressId: "EG_123", status: "EGRESS_STARTING" }, status: 200)
    stub_request(:post, "https://livekit.example.com/twirp/livekit.Egress/#{method}").to_return(
      status: status,
      body: body.to_json,
      headers: {
        "Content-Type" => "application/json",
      },
    )
  end
end

RSpec.configure { |c| c.include SysaruKitSpecHelper }

# frozen_string_literal: true

require_relative "../../plugin_helper"

# Kit rides Live's webhook endpoint; this proves a verified egress_ended
# reaches BroadcastManager without touching Live's own handling.
RSpec.describe "sysaru-kit webhook extension" do
  fab!(:room) { Fabricate(:live_room) }

  before { enable_sysaru_kit! }

  def signed_post(event)
    body = event.to_json
    token =
      JWT.encode(
        { iss: SiteSetting.live_livekit_api_key, sha256: Digest::SHA256.base64digest(body) },
        SiteSetting.live_livekit_api_secret,
        "HS256",
      )
    post "/live/livekit/webhook",
         params: body,
         headers: {
           "CONTENT_TYPE" => "application/json",
           "Authorization" => token,
         }
  end

  it "finalizes Kit's broadcast on egress_ended" do
    broadcast = Fabricate(:sk_broadcast, room_id: room.id, egress_id: "EG_K")
    signed_post(
      event: "egress_ended",
      egress_info: {
        egress_id: "EG_K",
        room_name: Live::Livekit.room_name(room),
        status: "EGRESS_COMPLETE",
      },
    )
    expect(response.status).to eq(200)
    expect(broadcast.reload).not_to be_live
    expect(broadcast.end_reason).to eq("completed")
  end

  it "ignores egress ids it does not own" do
    broadcast = Fabricate(:sk_broadcast, room_id: room.id, egress_id: "EG_K")
    signed_post(
      event: "egress_ended",
      egress_info: {
        egress_id: "EG_VOICE",
        room_name: Live::Livekit.room_name(room),
        status: "EGRESS_COMPLETE",
      },
    )
    expect(response.status).to eq(200)
    expect(broadcast.reload).to be_live
  end
end

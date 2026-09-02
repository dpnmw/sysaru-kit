# frozen_string_literal: true

require_relative "../../plugin_helper"

RSpec.describe SysaruKit::UserStreamsController do
  fab!(:room) { Fabricate(:voice_room, public: true, livekit_enabled: true) }
  fab!(:host) { Fabricate(:user) }
  fab!(:other) { Fabricate(:user) }
  fab!(:group) { Fabricate(:group).tap { |g| g.add(host) } }

  before do
    enable_sysaru_kit!
    SiteSetting.voice_allowed_groups = Group::AUTO_GROUPS[:trust_level_0].to_s
    SiteSetting.sysaru_kit_go_live_allowed_groups = group.id.to_s
  end

  it "requires login" do
    get "/sysaru-kit/rooms/#{room.id}/stream.json"
    expect(response.status).to eq(403)
  end

  it "reports can_go_live per group" do
    sign_in(host)
    get "/sysaru-kit/rooms/#{room.id}/stream.json"
    expect(response.parsed_body["can_go_live"]).to be(true)
    expect(response.parsed_body["platforms"]).to include("youtube", "custom")

    sign_in(other)
    get "/sysaru-kit/rooms/#{room.id}/stream.json"
    expect(response.parsed_body["can_go_live"]).to be(false)
  end

  it "refuses go live when not present in the room" do
    sign_in(host)
    post "/sysaru-kit/rooms/#{room.id}/stream.json",
         params: {
           destinations: [{ platform: "youtube", stream_key: "abc" }],
         }
    expect(response.status).to eq(403)
  end

  it "goes live to a bare key and saves the destination without echoing it" do
    stub_egress("StartRoomCompositeEgress")
    Voice::ParticipantTracker.add(room.id, host.id)
    sign_in(host)

    post "/sysaru-kit/rooms/#{room.id}/stream.json",
         params: {
           layout: "speaker",
           destinations: [{ platform: "youtube", stream_key: "abc-def" }],
         }
    expect(response.status).to eq(200)
    expect(response.parsed_body["stream"]["live"]).to be(true)
    expect(response.body).not_to include("abc-def")

    saved = SysaruKit::StreamDestination.find_by(user_id: host.id, room_id: room.id, platform: "youtube")
    expect(saved.rtmp_url).to eq("rtmp://a.rtmp.youtube.com/live2/abc-def")

    get "/sysaru-kit/rooms/#{room.id}/stream.json"
    expect(response.parsed_body["destinations"]).to eq([{ "platform" => "youtube", "saved" => true }])
  end

  it "replays a saved destination with use_saved" do
    SysaruKit::StreamDestination.create!(
      user: host,
      room_id: room.id,
      platform: "twitch",
      rtmp_url: "rtmp://live.twitch.tv/app/k",
    )
    stub =
      stub_request(:post, "https://livekit.example.com/twirp/livekit.Egress/StartRoomCompositeEgress")
        .with { |req| JSON.parse(req.body)["streamOutputs"].first["urls"] == ["rtmp://live.twitch.tv/app/k"] }
        .to_return(status: 200, body: { egressId: "EG_1" }.to_json)
    Voice::ParticipantTracker.add(room.id, host.id)
    sign_in(host)

    post "/sysaru-kit/rooms/#{room.id}/stream.json",
         params: {
           destinations: [{ platform: "twitch", use_saved: true }],
         }
    expect(response.status).to eq(200)
    expect(stub).to have_been_requested
  end

  it "lets only the starter, a manager or staff stop it" do
    Fabricate(:sk_broadcast, room_id: room.id, started_by_id: host.id)
    stub_egress("StopEgress", body: {})

    sign_in(other)
    delete "/sysaru-kit/rooms/#{room.id}/stream.json"
    expect(response.status).to eq(403)

    sign_in(host)
    delete "/sysaru-kit/rooms/#{room.id}/stream.json"
    expect(response.status).to eq(200)
    expect(response.parsed_body["stream"]["live"]).to be(false)
  end
end

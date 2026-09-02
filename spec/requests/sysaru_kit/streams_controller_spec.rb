# frozen_string_literal: true

require_relative "../../plugin_helper"

RSpec.describe SysaruKit::StreamsController do
  fab!(:admin)
  fab!(:room) { Fabricate(:voice_room, livekit_enabled: true) }

  before do
    enable_sysaru_kit!
    sign_in(admin)
  end

  it "lists rooms with stream state and never the saved urls" do
    PluginStore.set(
      "sysaru-kit",
      "stream_settings_#{room.id}",
      { "destinations" => { "youtube" => { "enabled" => true, "url" => "rtmp://a/secret" } }, "layout" => "grid" },
    )
    get "/admin/plugins/sysaru-kit/streams.json"
    expect(response.status).to eq(200)
    json = response.parsed_body
    expect(json["configured"]).to be(true)
    r = json["rooms"].find { |x| x["id"] == room.id }
    expect(r["saved_layout"]).to eq("grid")
    expect(r["destinations"]).to eq([{ "platform" => "youtube", "enabled" => true, "saved" => true }])
    expect(response.body).not_to include("secret")
  end

  it "saves destinations by platform and keeps a saved key when the field is blank" do
    put "/admin/plugins/sysaru-kit/streams/#{room.id}/settings.json",
        params: {
          layout: "vertical",
          destinations: [{ platform: "youtube", enabled: true, stream_key: "k1" }],
        }
    expect(response.status).to eq(200)

    put "/admin/plugins/sysaru-kit/streams/#{room.id}/settings.json",
        params: {
          layout: "vertical",
          destinations: [{ platform: "youtube", enabled: false }],
        }
    saved = PluginStore.get("sysaru-kit", "stream_settings_#{room.id}")
    expect(saved["destinations"]["youtube"]).to eq(
      { "enabled" => false, "url" => "rtmp://a.rtmp.youtube.com/live2/k1" },
    )
  end

  it "stores per-room broadcast quality, clamped, and reports it back" do
    put "/admin/plugins/sysaru-kit/streams/#{room.id}/settings.json",
        params: {
          layout: "vertical",
          encode: { width: "1080", height: "99999", framerate: "60", video_bitrate: "6000" },
        }
    expect(response.status).to eq(200)
    expect(response.parsed_body["encode"]).to eq(
      { "width" => 1080, "height" => 3840, "framerate" => 60, "video_bitrate" => 6000, "audio_bitrate" => 128 },
    )

    get "/admin/plugins/sysaru-kit/streams.json"
    r = response.parsed_body["rooms"].find { |x| x["id"] == room.id }
    expect(r["encode"]["width"]).to eq(1080)
  end

  it "starts the egress with the room's saved quality" do
    put "/admin/plugins/sysaru-kit/streams/#{room.id}/settings.json",
        params: {
          layout: "speaker",
          encode: { width: "1920", height: "1080", video_bitrate: "6000" },
          destinations: [{ platform: "youtube", enabled: true, stream_key: "k1" }],
        }
    stub =
      stub_request(:post, "https://livekit.example.com/twirp/livekit.Egress/StartRoomCompositeEgress")
        .with { |req| a = JSON.parse(req.body)["advanced"]; a["width"] == 1920 && a["height"] == 1080 && a["videoBitrate"] == 6000 }
        .to_return(status: 200, body: { egressId: "EG_2" }.to_json)
    post "/admin/plugins/sysaru-kit/streams/#{room.id}/start.json", params: { layout: "speaker" }
    expect(response.status).to eq(200)
    expect(stub).to have_been_requested
  end

  it "goes live with the enabled destinations" do
    stub =
      stub_request(:post, "https://livekit.example.com/twirp/livekit.Egress/StartRoomCompositeEgress")
        .with { |req| JSON.parse(req.body)["streamOutputs"].first["urls"] == ["rtmp://a.rtmp.youtube.com/live2/k1"] }
        .to_return(status: 200, body: { egressId: "EG_1" }.to_json)

    post "/admin/plugins/sysaru-kit/streams/#{room.id}/start.json",
         params: {
           layout: "speaker",
           destinations: [
             { platform: "youtube", enabled: true, stream_key: "k1" },
             { platform: "twitch", enabled: false, stream_key: "k2" },
           ],
         }
    expect(response.status).to eq(200)
    expect(stub).to have_been_requested
    expect(SysaruKit::Broadcast.live.where(room_id: room.id).count).to eq(1)
  end

  it "returns 409 when already live and 422 with no destinations" do
    Fabricate(:sk_broadcast, room_id: room.id)
    post "/admin/plugins/sysaru-kit/streams/#{room.id}/start.json", params: { destinations: [] }
    expect(response.status).to eq(409)

    SysaruKit::Broadcast.delete_all
    post "/admin/plugins/sysaru-kit/streams/#{room.id}/start.json", params: { destinations: [] }
    expect(response.status).to eq(422)
  end

  it "switches layout on a live stream" do
    Fabricate(:sk_broadcast, room_id: room.id, egress_id: "EG_1")
    stub_egress("UpdateLayout", body: {})
    put "/admin/plugins/sysaru-kit/streams/#{room.id}/layout.json", params: { layout: "grid" }
    expect(response.status).to eq(200)
    expect(SysaruKit::Broadcast.live.find_by(room_id: room.id).layout).to eq("grid")
  end

  it "schedules and clears" do
    put "/admin/plugins/sysaru-kit/streams/#{room.id}/schedule.json",
        params: {
          starts_at: 1.hour.from_now.iso8601,
        }
    expect(response.status).to eq(200)
    expect(SysaruKit::Schedule.find_by(room_id: room.id)).to be_present

    delete "/admin/plugins/sysaru-kit/streams/#{room.id}/schedule.json"
    expect(SysaruKit::Schedule.find_by(room_id: room.id)).to be_nil
  end
end

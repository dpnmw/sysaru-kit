# frozen_string_literal: true

require_relative "../../plugin_helper"

RSpec.describe SysaruKit::BroadcastController do
  fab!(:room) { Fabricate(:voice_room, slug: "morning-show") }
  fab!(:admin)
  fab!(:user)

  before { enable_sysaru_kit! }

  it "404s for anonymous visitors without a key" do
    get "/sysaru-kit/broadcast/morning-show"
    expect(response.status).to eq(404)
  end

  it "404s for a logged-in non-staff user" do
    sign_in(user)
    get "/sysaru-kit/broadcast/morning-show"
    expect(response.status).to eq(404)
  end

  it "404s for a wrong key" do
    Fabricate(:sk_broadcast, room_id: room.id, access_key: "right")
    get "/sysaru-kit/broadcast/morning-show?k=wrong"
    expect(response.status).to eq(404)
  end

  it "renders for the egress with the live key, without minting a token" do
    Fabricate(:sk_broadcast, room_id: room.id, access_key: "right")
    get "/sysaru-kit/broadcast/morning-show?k=right&layout=grid"
    expect(response.status).to eq(200)
    expect(response.headers["Content-Security-Policy"]).to include("connect-src * wss:")
    expect(response.body).to include('class="layout-grid"')
    boot = JSON.parse(Nokogiri::HTML5(response.body).at_css("#sk-boot").text)
    expect(boot["preview"]).to be(false)
    expect(boot["livekit_token"]).to be_nil
    expect(boot["participants_url"]).to include("/sysaru-kit/broadcast/morning-show/participants?k=right")
  end

  it "renders a preview for staff with a minted hidden token" do
    sign_in(admin)
    get "/sysaru-kit/broadcast/morning-show"
    expect(response.status).to eq(200)
    boot = JSON.parse(Nokogiri::HTML5(response.body).at_css("#sk-boot").text)
    expect(boot["preview"]).to be(true)
    payload = JWT.decode(boot["livekit_token"], SiteSetting.voice_livekit_api_secret, true, algorithm: "HS256").first
    expect(payload["video"]["hidden"]).to be(true)
    expect(payload["video"]["canPublish"]).to be(false)
    expect(payload["video"]["room"]).to eq(Voice::Livekit.room_name(room))
    expect(payload["sub"]).to start_with("sk-egress-")
  end

  it "serves the participants feed with the key" do
    Fabricate(:sk_broadcast, room_id: room.id, access_key: "right")
    Voice::ParticipantTracker.add(room.id, user.id)
    get "/sysaru-kit/broadcast/morning-show/participants?k=right"
    expect(response.status).to eq(200)
    json = response.parsed_body
    expect(json["streaming"]).to be(true)
    expect(json["participants"].map { |p| p["identity"] }).to eq([user.id.to_s])
    expect(json["participants"].first.keys).not_to include("email")
  end

  it "cache-busts the broadcast script, since /plugins/ is served immutable" do
    sign_in(admin)
    get "/sysaru-kit/broadcast/morning-show"
    src = Nokogiri::HTML5(response.body).css("script[src]").map { |n| n["src"] }.last
    expect(src).to match(%r{/plugins/sysaru-kit/javascripts/sysaru-kit-broadcast\.js\?v=\h{12}\z})
  end

  it "hides everything when the plugin is off" do
    SiteSetting.sysaru_kit_enabled = false
    sign_in(admin)
    get "/sysaru-kit/broadcast/morning-show"
    expect(response.status).to eq(404)
  end
end

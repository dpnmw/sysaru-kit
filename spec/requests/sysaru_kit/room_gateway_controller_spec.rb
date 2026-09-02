# frozen_string_literal: true

require_relative "../../plugin_helper"

RSpec.describe SysaruKit::RoomGatewayController do
  fab!(:room) { Fabricate(:voice_room, public: true) }
  fab!(:user)

  before do
    enable_sysaru_kit!
    SiteSetting.voice_allowed_groups = Group::AUTO_GROUPS[:trust_level_0].to_s
  end

  describe "#config" do
    it "is anonymous-safe and reports readiness" do
      get "/sysaru-kit/config.json"
      expect(response.status).to eq(200)
      json = response.parsed_body
      expect(json["installed"]).to be(true)
      expect(json["voice_rooms"]).to be(true)
      expect(json["layouts"]).to eq(%w[speaker grid vertical])
    end

    it "reports voice_rooms false when the policy is disabled" do
      SiteSetting.voice_livekit_room_policy = "disabled"
      get "/sysaru-kit/config.json"
      expect(response.parsed_body["voice_rooms"]).to be(false)
    end

    it "404s when the plugin is disabled" do
      SiteSetting.sysaru_kit_enabled = false
      get "/sysaru-kit/config.json"
      expect(response.status).to eq(404)
    end
  end

  describe "#snapshot" do
    it "returns the room, roster and stream in one payload" do
      Fabricate(:sk_broadcast, room_id: room.id)
      Voice::ParticipantTracker.add(room.id, user.id)
      sign_in(user)
      get "/sysaru-kit/rooms/#{room.id}/snapshot.json"
      expect(response.status).to eq(200)
      json = response.parsed_body
      expect(json["room"]["id"]).to eq(room.id)
      expect(json["room"]["streaming"]).to be(true)
      expect(json["participants"].map { |p| p["id"] }).to eq([user.id])
      expect(json["stream"]["live"]).to be(true)
      expect(json["stream"]["can_go_live"]).to be(false)
    end
  end

  describe "#beat" do
    it "rejects a beat without a participant session, returning the roster" do
      Voice::ParticipantTracker.add(room.id, user.id)
      sign_in(user)
      post "/sysaru-kit/rooms/#{room.id}/beat.json", params: { participant_session_id: "nope" }
      expect(response.status).to eq(403)
      expect(response.parsed_body["error"]).to eq("participant_session_required")
      expect(response.parsed_body["participants"].size).to eq(1)
    end

    it "refreshes presence with a valid session and returns the roster" do
      Voice::ParticipantTracker.add(room.id, user.id)
      session_id = Voice::ParticipantTracker.create_participant_session!(room.id, user.id)
      sign_in(user)
      post "/sysaru-kit/rooms/#{room.id}/beat.json",
           params: {
             participant_session_id: session_id,
             idle_state: "idle",
           }
      expect(response.status).to eq(200)
      json = response.parsed_body
      expect(json["participants"].first["idle_state"]).to eq("idle")
      expect(json["streaming"]).to be(false)
      expect(Voice::ParticipantTracker.get_metadata(room.id, user.id)[:idle_state]).to eq("idle")
    end

    it "does not resurrect presence after leave" do
      session_id = Voice::ParticipantTracker.create_participant_session!(room.id, user.id)
      Voice::ParticipantTracker.mark_left(room.id, user.id)
      sign_in(user)
      post "/sysaru-kit/rooms/#{room.id}/beat.json", params: { participant_session_id: session_id }
      expect(response.status).to eq(200)
      expect(Voice::ParticipantTracker.user_ids(room.id)).to be_empty
    end
  end
end

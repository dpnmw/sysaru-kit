# frozen_string_literal: true

require_relative "../../plugin_helper"

RSpec.describe SysaruKit::BroadcastManager do
  fab!(:admin)
  fab!(:room) { Fabricate(:live_room, livekit_enabled: true) }

  before { enable_sysaru_kit! }

  describe ".start!" do
    it "creates a live broadcast with the egress id and a fresh key" do
      stub = stub_egress("StartEgress")

      broadcast =
        described_class.start!(
          room,
          urls: ["rtmp://a.rtmp.youtube.com/live2/k"],
          layout: "vertical",
          actor: admin,
        )

      expect(broadcast).to be_live
      expect(broadcast.egress_id).to eq("EG_123")
      expect(broadcast.layout).to eq("vertical")
      expect(broadcast.access_key).to be_present
      expect(broadcast.started_by_id).to eq(admin.id)
      expect(stub).to have_been_requested
    end

    it "sends the broadcast page with the key as the composite template" do
      stub =
        stub_request(
          :post,
          "https://livekit.example.com/twirp/livekit.Egress/StartEgress",
        ).with { |req|
          json = JSON.parse(req.body)
          json["roomName"] == Live::Livekit.room_name(room) &&
            json["template"]["customBaseUrl"].start_with?("#{Discourse.base_url}/sysaru-kit/broadcast/#{room.slug}?k=") &&
            json["outputs"].first["stream"]["urls"] == ["rtmp://a/b"] &&
            json["advanced"]["width"] == 1080 && json["advanced"]["height"] == 1920
        }.to_return(status: 200, body: { egressId: "EG_9" }.to_json)

      described_class.start!(room, urls: ["rtmp://a/b"], layout: "vertical", actor: admin)
      expect(stub).to have_been_requested
    end

    it "falls back to the old call when the server has no StartEgress" do
      stub_egress("StartEgress", status: 404, body: { code: "bad_route" })
      old = stub_egress("StartRoomCompositeEgress")

      broadcast =
        described_class.start!(room, urls: ["rtmp://a/b"], layout: "speaker", actor: admin)

      expect(broadcast.egress_id).to eq("EG_123")
      expect(old).to have_been_requested
    end

    it "refuses a second stream on the same room" do
      Fabricate(:sk_broadcast, room_id: room.id)
      expect {
        described_class.start!(room, urls: ["rtmp://a/b"], layout: "speaker", actor: admin)
      }.to raise_error(described_class::Error) { |e| expect(e.status).to eq(:conflict) }
    end

    it "enforces the concurrency cap" do
      SiteSetting.sysaru_kit_max_concurrent_streams = 1
      Fabricate(:sk_broadcast)
      expect {
        described_class.start!(room, urls: ["rtmp://a/b"], layout: "speaker", actor: admin)
      }.to raise_error(described_class::Error) { |e| expect(e.status).to eq(:conflict) }
    end

    it "requires at least one rtmp url" do
      expect {
        described_class.start!(room, urls: ["https://nope"], layout: "speaker", actor: admin)
      }.to raise_error(described_class::Error) { |e| expect(e.status).to eq(:unprocessable_entity) }
    end

    it "raises the Live room policy from disabled to per_room" do
      SiteSetting.live_livekit_room_policy = "disabled"
      stub_egress("StartEgress")
      described_class.start!(room, urls: ["rtmp://a/b"], layout: "speaker", actor: admin)
      expect(SiteSetting.live_livekit_room_policy).to eq("per_room")
      expect(room.reload.livekit_enabled).to be(true)
    end

    it "records a failed row when the egress does not start" do
      stub_egress("StartEgress", status: 500, body: { msg: "boom" })
      expect {
        described_class.start!(room, urls: ["rtmp://a/b"], layout: "speaker", actor: admin)
      }.to raise_error(described_class::Error) { |e| expect(e.status).to eq(:service_unavailable) }
      last = SysaruKit::Broadcast.recent.first
      expect(last).not_to be_live
      expect(last.end_reason).to eq("failed")
      expect(SysaruKit::Broadcast.live.exists?(room_id: room.id)).to be(false)
    end
  end

  describe ".stop!" do
    it "stops the egress and closes the row even when LiveKit errors" do
      broadcast = Fabricate(:sk_broadcast, room_id: room.id)
      stub_egress("StopEgress", status: 500, body: {})
      described_class.stop!(room)
      expect(broadcast.reload).not_to be_live
      expect(broadcast.end_reason).to eq("stopped")
    end
  end

  describe ".handle_egress_ended" do
    it "finalizes a broadcast Kit owns and ignores others" do
      broadcast = Fabricate(:sk_broadcast, room_id: room.id, egress_id: "EG_A")
      described_class.handle_egress_ended("egressId" => "EG_ZZZ", "status" => "EGRESS_COMPLETE")
      expect(broadcast.reload).to be_live

      described_class.handle_egress_ended(
        "egress_id" => "EG_A",
        "status" => "EGRESS_FAILED",
        "error" => "rtmp refused",
      )
      broadcast.reload
      expect(broadcast).not_to be_live
      expect(broadcast.end_reason).to eq("failed")
      expect(broadcast.error).to eq("rtmp refused")
    end
  end

  describe ".reconcile!" do
    it "finalizes rows whose egress reached a final status" do
      broadcast = Fabricate(:sk_broadcast, room_id: room.id, egress_id: "EG_A")
      stub_egress("ListEgress", body: { items: [{ egressId: "EG_A", status: "EGRESS_ABORTED" }] })
      described_class.reconcile!
      expect(broadcast.reload.end_reason).to eq("aborted")
    end

    it "marks a broadcast lost only after the grace period" do
      SiteSetting.sysaru_kit_lost_egress_grace_minutes = 3
      broadcast = Fabricate(:sk_broadcast, room_id: room.id, egress_id: "EG_A", started_at: 1.minute.ago)
      stub_egress("ListEgress", body: { items: [] })
      described_class.reconcile!
      expect(broadcast.reload).to be_live

      broadcast.update!(started_at: 10.minutes.ago)
      described_class.reconcile!
      expect(broadcast.reload.end_reason).to eq("lost")
    end

    it "keeps rows when LiveKit cannot be reached" do
      broadcast = Fabricate(:sk_broadcast, room_id: room.id, egress_id: "EG_A", started_at: 1.hour.ago)
      stub_egress("ListEgress", status: 502, body: {})
      described_class.reconcile!
      expect(broadcast.reload).to be_live
    end
  end

  describe "stream state publish" do
    it "announces start and stop on the room channel" do
      messages =
        MessageBus.track_publish(Live.room_channel(room.id)) do
          b = Fabricate(:sk_broadcast, room_id: room.id)
          b.update!(stopped_at: Time.zone.now, end_reason: "stopped")
        end
      stream = messages.map(&:data).select { |d| d[:type] == "stream" }
      expect(stream.map { |d| d[:live] }).to eq([true, false])
    end
  end
end

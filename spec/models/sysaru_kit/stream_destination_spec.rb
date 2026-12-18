# frozen_string_literal: true

require_relative "../../plugin_helper"

RSpec.describe SysaruKit::StreamDestination do
  describe ".resolve_url" do
    it "assembles well-known ingest URLs from a bare key" do
      expect(described_class.resolve_url("youtube", key: "abcd-1234")).to eq(
        "rtmp://a.rtmp.youtube.com/live2/abcd-1234",
      )
      expect(described_class.resolve_url("twitch", key: "live_1")).to eq(
        "rtmp://live.twitch.tv/app/live_1",
      )
    end

    it "rejects keys that try to change the path" do
      expect(described_class.resolve_url("youtube", key: "a/b")).to be_nil
      expect(described_class.resolve_url("youtube", key: "a?b")).to be_nil
      expect(described_class.resolve_url("youtube", key: "")).to be_nil
    end

    it "accepts only rtmp(s) custom URLs" do
      expect(described_class.resolve_url("custom", url: "rtmps://h/app/k")).to eq("rtmps://h/app/k")
      expect(described_class.resolve_url("custom", url: "https://h/app/k")).to be_nil
      expect(described_class.resolve_url("custom", url: "rtmp://h/app k")).to be_nil
    end

    it "returns nil for unknown platforms" do
      expect(described_class.resolve_url("vimeo", key: "x")).to be_nil
    end
  end
end

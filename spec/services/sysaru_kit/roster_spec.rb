# frozen_string_literal: true

require_relative "../../plugin_helper"

RSpec.describe SysaruKit::Roster do
  fab!(:room) { Fabricate(:voice_room, slug: "watercooler") }

  before { enable_sysaru_kit! }

  describe "ticker text" do
    let(:prefix) { described_class.opener_prefix(room) }

    it "rebuilds Voice's thread opener wrapper from the locale" do
      expect(prefix).to eq("In #watercooler::room - ")
    end

    it "strips the wrapper off the message that opened the session" do
      expect(
        described_class.ticker_text("In #watercooler::room - Hey how's things", prefix),
      ).to eq("Hey how's things")
    end

    it "drops the raw hashtag type suffix wherever it appears" do
      expect(described_class.ticker_text("see #watercooler::room later", prefix)).to eq(
        "see #watercooler later",
      )
    end

    it "leaves an ordinary message alone, minus whitespace runs" do
      expect(described_class.ticker_text("Hey   how's\n things", prefix)).to eq("Hey how's things")
    end

    it "survives a room whose slug is not in the wrapper" do
      expect(described_class.ticker_text("In #other::room - hello", prefix)).to eq(
        "In #other - hello",
      )
    end
  end
end

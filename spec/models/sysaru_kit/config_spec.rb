# frozen_string_literal: true

require_relative "../../plugin_helper"

RSpec.describe SysaruKit::Config do
  it "reads defaults for keys that were never stored" do
    expect(described_class.value("design", "accent_color")).to eq("#d4af37")
    expect(described_class.section("features")["show_chat_ticker"]).to eq("true")
  end

  it "layers stored rows over the defaults" do
    described_class.write("design", "accent_color", "#123456")
    section = described_class.section("design")
    expect(section["accent_color"]).to eq("#123456")
    expect(section["text_color"]).to eq("#ffffff")
  end

  it "knows only the keys in DEFAULTS" do
    expect(described_class.known_key?("design", "accent_color")).to be(true)
    expect(described_class.known_key?("design", "nope")).to be(false)
    expect(described_class.known_key?("bogus", "accent_color")).to be(false)
  end

  it "truncates oversized values" do
    record = described_class.write("features", "cta_text", "x" * 20_000)
    expect(record.config_value.length).to eq(described_class::MAX_VALUE_LENGTH)
  end
end

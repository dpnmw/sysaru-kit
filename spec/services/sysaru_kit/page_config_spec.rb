# frozen_string_literal: true

require_relative "../../plugin_helper"

RSpec.describe SysaruKit::PageConfig do
  fab!(:room) { Fabricate(:voice_room, name: "Morning Show") }

  before { enable_sysaru_kit! }

  it "builds a complete config from defaults" do
    config = described_class.build(room, "speaker")
    expect(config[:room][:slug]).to eq(room.slug)
    expect(config[:room][:name]).to eq("Morning Show")
    expect(config[:design][:accent_color]).to eq("#d4af37")
    expect(config[:features][:chat_ticker]).to be(true)
    expect(config[:features][:cta]).to be(false)
  end

  it "refuses colours, fonts and opacities that could break the inline CSS" do
    SysaruKit::Config.write("design", "accent_color", "red; } body { display:none")
    SysaruKit::Config.write("design", "font_family", "Outfit\"; @import url(x)")
    SysaruKit::Config.write("design", "background_image_opacity", "abc")
    config = described_class.build(room, "speaker")
    expect(config[:design][:accent_color]).to eq("#d4af37")
    expect(config[:design][:font_family]).to eq("Outfit import urlx")
    expect(config[:design][:background_image_opacity]).to eq(0.06)
  end

  it "only enables the CTA once there is a line to show" do
    SysaruKit::Config.write("features", "show_cta", "true")
    SysaruKit::Config.write("features", "cta_text", "")
    expect(described_class.build(room, "speaker")[:features][:cta]).to be(false)

    SysaruKit::Config.write("features", "cta_text", "Listen live on sysaru.app")
    features = described_class.build(room, "speaker")[:features]
    expect(features[:cta]).to be(true)
    expect(features[:cta_text]).to eq("Listen live on sysaru.app")
  end

  it "prefers the portrait image for the vertical layout" do
    SysaruKit::Config.write("design", "background_image_url", "/uploads/wide.png")
    SysaruKit::Config.write("design", "background_image_vertical_url", "/uploads/tall.png")
    SysaruKit::Config.write("features", "show_background_image", "true")
    expect(described_class.build(room, "vertical")[:design][:background_image_url]).to end_with(
      "/uploads/tall.png",
    )
    expect(described_class.build(room, "speaker")[:design][:background_image_url]).to end_with(
      "/uploads/wide.png",
    )
  end

  it "uses the title override when set" do
    SysaruKit::Config.write("design", "title_override", "Live from the studio")
    expect(described_class.build(room, "speaker")[:room][:name]).to eq("Live from the studio")
  end
end

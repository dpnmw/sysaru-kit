# frozen_string_literal: true

require_relative "../../plugin_helper"

RSpec.describe SysaruKit::AdminConfigsController do
  fab!(:admin)
  fab!(:user)

  before { enable_sysaru_kit! }

  it "is admin only" do
    sign_in(user)
    get "/admin/plugins/sysaru-kit/configs/design.json"
    expect(response.status).to eq(404)
  end

  it "returns the merged section" do
    sign_in(admin)
    get "/admin/plugins/sysaru-kit/configs/features.json"
    expect(response.status).to eq(200)
    keys = response.parsed_body["configs"].map { |c| c["key"] }
    expect(keys).to include("show_chat_ticker", "show_recording_badge", "cta_text")
  end

  it "404s unknown sections" do
    sign_in(admin)
    get "/admin/plugins/sysaru-kit/configs/secrets.json"
    expect(response.status).to eq(404)
  end

  it "writes known keys, creating rows on demand, and reports unknown ones" do
    sign_in(admin)
    SysaruKit::Config.where(config_type: "features").delete_all

    put "/admin/plugins/sysaru-kit/configs/features.json",
        params: {
          configs: {
            show_chat_ticker: "false",
          },
        }
    expect(response.status).to eq(200)
    expect(SysaruKit::Config.value("features", "show_chat_ticker")).to eq("false")

    put "/admin/plugins/sysaru-kit/configs/features.json", params: { configs: { bogus: "1" } }
    expect(response.status).to eq(422)
    expect(response.parsed_body["errors"].first).to include("bogus")
  end
end

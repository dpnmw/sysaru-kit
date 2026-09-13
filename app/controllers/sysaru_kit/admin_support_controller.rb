# frozen_string_literal: true

module SysaruKit
  # Backs the Support tab: installed version against the latest public
  # release. The plugin is free, so there is no licence to check here.
  class AdminSupportController < ::Admin::AdminController
    requires_plugin SysaruKit::PLUGIN_NAME

    REPO = "dpnmw/sysaru-kit"
    LATEST_CACHE_KEY = "sysaru_kit_latest_release"
    LATEST_TTL = 6.hours

    def status
      render json: {
               version: installed_version,
               latest_version: latest_version,
               repo_url: "https://github.com/#{REPO}",
             }
    end

    private

    def installed_version
      plugin = Discourse.plugins.find { |p| p.metadata.name == SysaruKit::PLUGIN_NAME }
      plugin&.metadata&.version || "unknown"
    end

    # Cached so opening the tab does not hit GitHub every time. nil when the
    # repo is unreachable or has no releases; the tab shows "Unavailable".
    def latest_version
      Discourse.cache.fetch(LATEST_CACHE_KEY, expires_in: LATEST_TTL) { fetch_latest_version }
    rescue StandardError
      nil
    end

    def fetch_latest_version
      response =
        Excon.get(
          "https://api.github.com/repos/#{REPO}/releases/latest",
          headers: {
            "Accept" => "application/vnd.github+json",
            "User-Agent" => "SysaruKit/#{installed_version}",
          },
          connect_timeout: 3,
          read_timeout: 5,
        )
      return nil unless response.status == 200

      tag = JSON.parse(response.body)["tag_name"].to_s
      tag.blank? ? nil : tag.delete_prefix("v")
    rescue Excon::Error, JSON::ParserError, SocketError
      nil
    end
  end
end

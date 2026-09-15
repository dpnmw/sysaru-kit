# frozen_string_literal: true

module SysaruKit
  # Backs the Support tab with the installed version.
  class AdminSupportController < ::Admin::AdminController
    requires_plugin SysaruKit::PLUGIN_NAME

    def status
      render json: { version: installed_version }
    end

    private

    def installed_version
      plugin = Discourse.plugins.find { |p| p.metadata.name == SysaruKit::PLUGIN_NAME }
      plugin&.metadata&.version || "unknown"
    end
  end
end

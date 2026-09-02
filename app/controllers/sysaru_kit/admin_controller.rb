# frozen_string_literal: true

module SysaruKit
  # Serves the admin tab shells; the Ember route map does the rest.
  class AdminController < ::Admin::AdminController
    requires_plugin SysaruKit::PLUGIN_NAME

    def index
    end
  end
end

# frozen_string_literal: true

module SysaruKit
  # Backs the Analytics tab. Aggregate counts only; nothing returned here
  # identifies a member or exposes a stream key.
  class AdminAnalyticsController < ::Admin::AdminController
    requires_plugin SysaruKit::PLUGIN_NAME

    def show
      render json: SysaruKit::AnalyticsReport.new(params[:days]).call
    end
  end
end

# frozen_string_literal: true

# name: sysaru-kit
# about: A broadcast and companion plugin for Discourse Voice by Sysaru.app
# version: 1.0.0
# authors: DPN Media Works
# url: https://github.com/dpnmw/sysaru-kit
# required_version: 3.6.0

enabled_site_setting :sysaru_kit_enabled

register_asset "stylesheets/common/sysaru-kit.scss"
register_asset "stylesheets/common/sysaru-kit-admin.scss", :admin

register_svg_icon "podcast"
register_svg_icon "tower-broadcast"

add_admin_route "sysaru_kit.admin.title", "sysaru-kit", use_new_show_route: true, icon: "podcast"

# Boot guard. Discourse evaluates this file inside Plugin::Instance#activate!
# with no rescue of its own, and notify_after_initialize re-raises anything
# that is not a missing table during a first migration. An exception raised
# from here therefore fails the whole boot, and a failed boot fails
# ./launcher rebuild, which stopped the running container before it started
# bootstrapping. The forum goes down and stays down.
#
# So nothing in this file is allowed to raise. What the guard guarantees is
# that the forum boots: a load failure leaves the plugin completely
# uninitialised, and a failure part way through after_initialize leaves
# whatever registered before it in place, because that cannot be unwound.
# Either way it is a support ticket rather than an outage.
#
# ScriptError is named alongside StandardError because a syntax error in a
# required file is a ScriptError, which would otherwise go straight past the
# rescue, and a broken file is the likeliest way a bad release lands here.
#
# Rails.logger does not exist yet during activate!, which runs from
# config/application.rb, so the reporter falls back to stderr. Calling it
# unguarded is itself a way to fail the boot.
sysaru_kit_boot_failed = ->(phase, e) do
  message = "[sysaru-kit] #{phase} failed, plugin inactive: #{e.class}: #{e.message}\n" +
    Array(e.backtrace).first(10).join("\n")
  logger = (defined?(Rails) && Rails.respond_to?(:logger)) ? Rails.logger : nil
  logger ? logger.error(message) : STDERR.puts(message)
end
sysaru_kit_loaded = true

begin
  require_relative "lib/sysaru_kit"
rescue StandardError, ScriptError => e
  sysaru_kit_loaded = false
  sysaru_kit_boot_failed.call("load", e)
end

after_initialize do
  # The required files above did not load, so nothing below can run.
  next unless sysaru_kit_loaded

  # Kit is an addon for Discourse Voice (plugins/voice in core). Plugins
  # load alphabetically, so Voice's constants exist by the time this runs;
  # without them there is nothing to broadcast and every route stays dark.
  unless SysaruKit.voice?
    Rails.logger.warn("[sysaru-kit] Discourse Voice plugin not found; sysaru-kit is inactive")
    next
  end

  require_relative "lib/sysaru_kit/support_report"
  require_relative "lib/sysaru_kit/livekit"
  require_relative "lib/sysaru_kit/scenes"
  require_relative "lib/sysaru_kit/capture"
  require_relative "lib/sysaru_kit/livekit_eligibility"
  require_relative "lib/sysaru_kit/webhook_extension"
  require_relative "app/models/sysaru_kit/config"
  require_relative "app/models/sysaru_kit/broadcast"
  require_relative "app/models/sysaru_kit/schedule"
  require_relative "app/models/sysaru_kit/stream_destination"
  require_relative "app/services/sysaru_kit/egress_client"
  require_relative "app/services/sysaru_kit/broadcast_manager"
  require_relative "app/services/sysaru_kit/roster"
  require_relative "app/services/sysaru_kit/diagnostics"
  require_relative "app/services/sysaru_kit/page_config"
  require_relative "app/services/sysaru_kit/analytics_report"
  require_relative "app/controllers/sysaru_kit/admin_controller"
  require_relative "app/controllers/sysaru_kit/admin_configs_controller"
  require_relative "app/controllers/sysaru_kit/admin_capture_controller"
  require_relative "app/controllers/sysaru_kit/admin_uploads_controller"
  require_relative "app/controllers/sysaru_kit/admin_support_controller"
  require_relative "app/controllers/sysaru_kit/admin_analytics_controller"
  require_relative "app/controllers/sysaru_kit/broadcast_controller"
  require_relative "app/controllers/sysaru_kit/streams_controller"
  require_relative "app/jobs/scheduled/sysaru_kit_reconcile_broadcasts"

  Discourse::Application.routes.append { mount ::SysaruKit::Engine, at: "/sysaru-kit" }

  # Voice verifies and dispatches the webhook; Kit sees egress_ended
  # afterwards.
  ::Voice::LivekitWebhooksController.prepend(SysaruKit::WebhookExtension)

  # Belt and braces alongside the UploadReference pin: a design image is
  # "in use" while its URL is stored in sk_configs.
  register_upload_in_use do |upload|
    begin
      %w[background_image_url background_image_vertical_url logo_url].any? do |key|
        url = SysaruKit::Config.value("design", key).to_s
        url.present? && (url == upload.url || url == upload.short_url)
      end
    rescue ActiveRecord::StatementInvalid
      false
    end
  end

  # Rooms advertise whether they are being live streamed. Clients use this
  # to distinguish "people are in the room" from "this session is broadcast
  # beyond the room": nobody should mistake a streamed session for a
  # private one. The directory serializes with an anonymous guardian, so
  # this must not depend on scope. Rescued so a not-yet-migrated site just
  # serializes false.
  ::Voice::RoomSerializer.class_eval do
    attributes :streaming

    def streaming
      SysaruKit::BroadcastManager.streaming?(object.id)
    end
  end

  on(:user_destroyed) do |user|
    SysaruKit::StreamDestination.where(user_id: user.id).delete_all
    SysaruKit::Broadcast.where(started_by_id: user.id).update_all(started_by_id: nil)
  end

  # A room deleted on the Voice side takes its broadcast state with it.
  ::Voice::Room.class_eval do
    after_destroy do
      SysaruKit::Broadcast.live.where(room_id: id).find_each do |b|
        SysaruKit::EgressClient.stop_stream(b.egress_id)
        b.update(stopped_at: Time.zone.now, end_reason: "aborted")
      end
      SysaruKit::Schedule.where(room_id: id).delete_all
      SysaruKit::StreamDestination.where(room_id: id).delete_all
    rescue StandardError => e
      Rails.logger.warn("[sysaru-kit] room cleanup failed: #{e.message}")
    end
  end
rescue StandardError, ScriptError => e
  sysaru_kit_boot_failed.call("initialization", e)
end

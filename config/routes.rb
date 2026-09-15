# frozen_string_literal: true

SysaruKit::Engine.routes.draw do
  # Anonymous-safe capability probe for the app ("404 = not installed").
  get "config" => "room_gateway#config"

  # Broadcast page + feeds, gated by the per-stream key or a staff session.
  get "broadcast/:slug" => "broadcast#show"
  get "broadcast/:slug/participants" => "broadcast#participants"
  get "broadcast/:slug/chat" => "broadcast#chat"

  # Group-gated Go Live (user facing; the admin streams tab is separate).
  get "rooms/:room_id/stream" => "user_streams#show"
  post "rooms/:room_id/stream" => "user_streams#create"
  delete "rooms/:room_id/stream" => "user_streams#destroy"

  # App gateway: consolidated Voice + stream reads (see RoomGatewayController).
  get "rooms/:room_id/snapshot" => "room_gateway#snapshot"
  post "rooms/:room_id/beat" => "room_gateway#beat"
end

Discourse::Application.routes.draw do
  scope "/admin/plugins/sysaru-kit", constraints: AdminConstraint.new do
    # Core only routes /admin/plugins/:plugin_id itself. Each tab needs an
    # HTML route so a hard reload on a tab URL boots the Ember app instead
    # of 404ing; the route map then takes over client side.
    scope format: false do
      get "/sk-overview" => "sysaru_kit/admin#index"
      get "/sk-analytics" => "sysaru_kit/admin#index"
      get "/sk-broadcast" => "sysaru_kit/admin#index"
      get "/sk-design" => "sysaru_kit/admin#index"
      get "/sk-streams" => "sysaru_kit/admin#index"
      get "/sk-preview" => "sysaru_kit/admin#index"
      get "/sk-capture" => "sysaru_kit/admin#index"
      get "/sk-support" => "sysaru_kit/admin#index"
    end
  end

  scope "/admin/plugins/sysaru-kit", constraints: AdminConstraint.new, format: :json do
    get "/configs/:config_type" => "sysaru_kit/admin_configs#show"
    put "/configs/:config_type" => "sysaru_kit/admin_configs#bulk_update"
    post "/pin-upload" => "sysaru_kit/admin_uploads#pin"

    # Analytics tab: aggregate broadcast figures for a 7, 30 or 90 day range.
    get "/analytics" => "sysaru_kit/admin_analytics#show"

    get "/streams" => "sysaru_kit/streams#index"
    post "/streams/probe" => "sysaru_kit/streams#probe"
    post "/streams/:room_id/start" => "sysaru_kit/streams#start"
    post "/streams/:room_id/stop" => "sysaru_kit/streams#stop"
    put "/streams/:room_id/layout" => "sysaru_kit/streams#layout"
    put "/streams/:room_id/settings" => "sysaru_kit/streams#save_settings"
    put "/streams/:room_id/schedule" => "sysaru_kit/streams#schedule"
    delete "/streams/:room_id/schedule" => "sysaru_kit/streams#unschedule"

    # Capture: URLs for an external switcher's browser source, and the keys
    # behind them. POST mints or rotates, DELETE revokes.
    get "/capture" => "sysaru_kit/admin_capture#index"
    post "/capture/:room_id" => "sysaru_kit/admin_capture#create"
    delete "/capture/:room_id/:id" => "sysaru_kit/admin_capture#destroy"

    # Support tab: installed version against the latest GitHub release.
    get "/support/status" => "sysaru_kit/admin_support#status"
  end
end

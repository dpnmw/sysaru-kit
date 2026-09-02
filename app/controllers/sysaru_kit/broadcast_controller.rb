# frozen_string_literal: true

module SysaruKit
  # The broadcast page and its two data feeds. Loaded by LiveKit's egress
  # recorder (headless Chrome, cookieless, cannot send auth headers), so
  # access is by a per-stream key baked into the egress template URL, or by
  # a staff session for the admin preview. Everyone else gets a 404 so the
  # route never confirms that a room exists.
  class BroadcastController < ::ApplicationController
    requires_plugin SysaruKit::PLUGIN_NAME

    skip_before_action :check_xhr,
                       :redirect_to_login_if_required,
                       :redirect_to_profile_if_required,
                       :verify_authenticity_token,
                       :preload_json,
                       raise: false

    before_action :ensure_available!
    before_action :load_room
    before_action :authorize_egress!
    before_action :disable_mini_profiler

    layout false

    # Google Fonts, the Voice-vendored LiveKit ESM bundle, avatars on the
    # CDN and a WebSocket to the SFU all fall outside the site policy. Set
    # here, on this response only: core's CSP middleware backs off when the
    # header is already present.
    BROADCAST_CSP =
      "default-src 'self' https: data: blob:; " \
        "img-src * data: blob:; " \
        "font-src https://fonts.gstatic.com data:; " \
        "style-src 'self' 'unsafe-inline' https://fonts.googleapis.com; " \
        "script-src 'self' 'unsafe-inline' blob:; " \
        "media-src * blob:; " \
        "connect-src * wss: ws:; " \
        "frame-ancestors 'self';"

    def show
      @layout = Broadcast::LAYOUTS.include?(params[:layout]) ? params[:layout] : "speaker"
      @preview = @broadcast.nil?
      @livekit_url = SysaruKit.livekit_url
      # LiveKit appends url= and token= for the recorder; a token is minted
      # here only for the staff preview, which has no egress behind it.
      @livekit_token = @preview ? SysaruKit::Livekit.egress_token(@room) : nil
      @page_config = PageConfig.build(@room, @layout, broadcast: @broadcast)
      @assets_version = defined?(DiscourseVoiceAssets::VERSION) ? DiscourseVoiceAssets::VERSION : nil

      response.headers["Content-Security-Policy"] = BROADCAST_CSP
      response.headers["X-Robots-Tag"] = "noindex, nofollow"
      render :show, layout: false, content_type: "text/html"
    end

    def participants
      render json: {
               recording: Roster.recording?(@room),
               streaming: @broadcast.present?,
               participants: Roster.for_broadcast(@room),
             }
    end

    def chat
      render json: { messages: Roster.chat_messages(@room) }
    end

    private

    def ensure_available!
      raise Discourse::NotFound unless SysaruKit.enabled? && SysaruKit.voice_enabled?
    end

    def load_room
      @room = ::Voice::Room.find_by(slug: params[:slug])
      raise Discourse::NotFound unless @room
    end

    def authorize_egress!
      @broadcast = Broadcast.live.find_by(room_id: @room.id)
      return if valid_access_key? || current_user&.staff?

      raise Discourse::NotFound
    end

    def valid_access_key?
      stored = @broadcast&.access_key.to_s
      stored.present? && ActiveSupport::SecurityUtils.secure_compare(params[:k].to_s, stored)
    end

    def disable_mini_profiler
      Rack::MiniProfiler.deauthorize_request if defined?(Rack::MiniProfiler)
    end
  end
end

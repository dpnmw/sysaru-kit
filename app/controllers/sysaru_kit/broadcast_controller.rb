# frozen_string_literal: true

module SysaruKit
  # The broadcast page and its two data feeds. Three ways in, because three
  # different things load it:
  #
  #   egress   — LiveKit's recorder (headless Chrome, cookieless, cannot send
  #              auth headers), by the per-stream key in the template URL.
  #              LiveKit appends its own url= and token=.
  #   capture  — an external switcher's browser source (OBS and friends), by
  #              a per-room capture key. Cookieless too, so the token is
  #              minted here. This is the no-egress path.
  #   preview  — a staff session on the admin Preview tab, which fills an
  #              empty room with placeholder tiles so a design can be judged.
  #
  # Everyone else gets a 404 so the route never confirms that a room exists.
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
      # Capture renders exactly like a live broadcast: real roster, running
      # ON AIR timer, no placeholders. Preview is the one that fakes an empty
      # room, and it must not win here, or a switcher would be told to
      # broadcast people who are not in the room.
      @preview = @broadcast.nil? && !@capture
      @livekit_url = SysaruKit.livekit_url
      # LiveKit appends url= and token= for its own recorder. Every other way
      # in mints the token here, including capture while an egress happens to
      # be running: a switcher must not lose its feed because somebody
      # started a server-side stream alongside it.
      @livekit_token =
        if @preview || @capture
          SysaruKit::Livekit.egress_token(@room)
        end
      # Scene params are read for capture and preview only. Egress builds its
      # own URL and carries none, so its render is unchanged either way; not
      # reading them there keeps the recorder's frame provably identical to
      # what the Streams tab configured.
      overrides =
        if @capture || @preview
          SysaruKit::Scenes.overrides_from(params)
        end
      @page_config = PageConfig.build(@room, @layout, broadcast: @broadcast, overrides: overrides)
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
      @capture = SysaruKit::Capture.valid?(@room.id, params[:c])
      # Held for the view: the feeds are separate requests through this same
      # gate, and a capture browser has no cookie to fall back on.
      @capture_key = params[:c].to_s if @capture
      return if @capture || valid_access_key? || current_user&.staff?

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

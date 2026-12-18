# frozen_string_literal: true

module ::SysaruKit
  PLUGIN_NAME = "sysaru-kit"
  PLUGIN_DIR = File.expand_path("..", __dir__)

  def self.enabled?
    SiteSetting.sysaru_kit_enabled
  end

  # Discourse Live is the core plugin (plugins/live in discourse/discourse).
  # Kit is an addon: without Live there are no rooms to broadcast, so every
  # entry point checks this first.
  def self.live?
    defined?(::Live) && SiteSetting.respond_to?(:live_enabled)
  end

  def self.live_enabled?
    live? && SiteSetting.live_enabled
  end

  def self.livekit_configured?
    livekit_url.present? && livekit_api_key.present? && livekit_api_secret.present?
  end

  # True when a broadcast could be started somewhere on this forum: plugin
  # on, Live on, LiveKit reachable, and rooms allowed onto LiveKit at all.
  def self.live_rooms_ready?
    return false unless enabled? && live_enabled?
    return false unless livekit_configured?
    return false if SiteSetting.live_livekit_room_policy == "disabled"

    true
  end

  # The connection is Live's, not ours. The egress has to join the very
  # rooms Live created on the very cluster it created them on, so a second
  # set of credentials could only ever be wrong. Read straight through.
  def self.livekit_url
    live? ? SiteSetting.live_livekit_url : ""
  end

  def self.livekit_api_key
    live? ? SiteSetting.live_livekit_api_key : ""
  end

  def self.livekit_api_secret
    live? ? SiteSetting.live_livekit_api_secret : ""
  end

  # Derived from the signaling URL unless an explicit egress URL is set.
  def self.egress_api_url
    return SiteSetting.sysaru_kit_egress_url if SiteSetting.sysaru_kit_egress_url.present?

    livekit_url.sub(/\Awss:/, "https:").sub(/\Aws:/, "http:")
  end

  # Live names its LiveKit rooms "#{prefix}-r#{room.id}"; the broadcast must
  # join exactly that room, so always ask Live rather than guessing.
  def self.livekit_room_name(room)
    ::Live::Livekit.room_name(room)
  end

  # Form-encoded arrays of hashes arrive as Parameters keyed "0", "1", ...;
  # JSON bodies arrive as real arrays. Normalize both to an array of
  # indifferent-access hashes.
  def self.param_list(raw)
    list = raw.respond_to?(:to_unsafe_h) ? raw.to_unsafe_h.values : Array(raw)
    list.filter_map do |entry|
      entry = entry.to_unsafe_h if entry.respond_to?(:to_unsafe_h)
      next unless entry.respond_to?(:to_h)
      entry.to_h.with_indifferent_access
    end
  end

  # Discourse serves everything under /plugins/ with a one year expiry and
  # Cache-Control: immutable (see its nginx config), because those paths are
  # normally version stamped. Ours is not, so without a cache buster a
  # deploy that changes the broadcast script would never reach a browser or
  # an egress Chrome that had already fetched it. Content digest, so the URL
  # changes exactly when the file does.
  def self.broadcast_script_url
    "#{Discourse.base_url}/plugins/sysaru-kit/javascripts/sysaru-kit-broadcast.js?v=#{asset_digest}"
  end

  def self.asset_digest
    @asset_digest ||=
      begin
        path = File.join(PLUGIN_DIR, "public", "javascripts", "sysaru-kit-broadcast.js")
        Digest::SHA1.file(path).hexdigest[0, 12]
      rescue StandardError
        # No digest means no busting, so fall back to something that at
        # least changes on every boot rather than pinning a stale file.
        Time.now.to_i.to_s
      end
  end

  def self.broadcast_url(room)
    "#{Discourse.base_url}/sysaru-kit/broadcast/#{room.slug}"
  end
end

require_relative "sysaru_kit/engine"

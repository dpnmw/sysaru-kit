# frozen_string_literal: true

module ::SysaruKit
  PLUGIN_NAME = "sysaru-kit"
  PLUGIN_DIR = File.expand_path("..", __dir__)

  def self.enabled?
    SiteSetting.sysaru_kit_enabled
  end

  # Discourse Voice is the core plugin (plugins/voice in discourse/discourse,
  # the renamed successor of resenha). Kit is an addon: without Voice there
  # are no rooms to broadcast, so every entry point checks this first.
  def self.voice?
    defined?(::Voice) && SiteSetting.respond_to?(:voice_enabled)
  end

  def self.voice_enabled?
    voice? && SiteSetting.voice_enabled
  end

  def self.livekit_configured?
    livekit_url.present? && livekit_api_key.present? && livekit_api_secret.present?
  end

  # True when a broadcast could be started somewhere on this forum: plugin
  # on, Voice on, LiveKit reachable, and rooms allowed onto LiveKit at all.
  def self.voice_rooms_ready?
    return false unless enabled? && voice_enabled?
    return false unless livekit_configured?
    return false if SiteSetting.voice_livekit_room_policy == "disabled"

    true
  end

  # The kit settings are overrides; blank falls through to Voice's own
  # LiveKit connection, which is the normal case since the egress must join
  # the same cluster the rooms run on.
  def self.livekit_url
    SiteSetting.sysaru_kit_livekit_url.presence ||
      (SiteSetting.respond_to?(:voice_livekit_url) ? SiteSetting.voice_livekit_url : "")
  end

  def self.livekit_api_key
    SiteSetting.sysaru_kit_livekit_api_key.presence ||
      (SiteSetting.respond_to?(:voice_livekit_api_key) ? SiteSetting.voice_livekit_api_key : "")
  end

  def self.livekit_api_secret
    SiteSetting.sysaru_kit_livekit_api_secret.presence ||
      (
        if SiteSetting.respond_to?(:voice_livekit_api_secret)
          SiteSetting.voice_livekit_api_secret
        else
          ""
        end
      )
  end

  # The Twirp services listen over HTTP(S) on the same host that serves the
  # SFU's WebSocket signaling unless an explicit egress URL is set.
  def self.egress_api_url
    return SiteSetting.sysaru_kit_egress_url if SiteSetting.sysaru_kit_egress_url.present?

    livekit_url.sub(/\Awss:/, "https:").sub(/\Aws:/, "http:")
  end

  # Voice names its LiveKit rooms "#{prefix}-r#{room.id}"; the broadcast must
  # join exactly that room, so always ask Voice rather than guessing.
  def self.livekit_room_name(room)
    ::Voice::Livekit.room_name(room)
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

  def self.broadcast_url(room)
    "#{Discourse.base_url}/sysaru-kit/broadcast/#{room.slug}"
  end
end

require_relative "sysaru_kit/engine"

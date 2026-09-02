# frozen_string_literal: true

module SysaruKit
  # Per-user, per-room saved RTMP destination. The raw URL (which embeds the
  # stream key) is stored server side on first use and never serialized back
  # to any client; the API only ever reports platform presence (saved: true).
  # Room-level destinations remain the admin streams tab's concern: a
  # group-permitted host streams to their OWN channel, never the forum's keys.
  class StreamDestination < ActiveRecord::Base
    self.table_name = "sk_stream_destinations"

    PLATFORMS = %w[youtube facebook twitch kick custom].freeze

    # Well-known ingest endpoints; the client sends only the bare stream key
    # for these and the URL is assembled server side.
    INGEST = {
      "youtube" => "rtmp://a.rtmp.youtube.com/live2/%<key>s",
      "facebook" => "rtmps://live-api-s.facebook.com:443/rtmp/%<key>s",
      "twitch" => "rtmp://live.twitch.tv/app/%<key>s",
      "kick" => "rtmps://fa723fc1b171.global-contribute.live-video.net/app/%<key>s",
    }.freeze

    belongs_to :user

    validates :platform, inclusion: { in: PLATFORMS }
    validates :rtmp_url, presence: true, format: { with: %r{\Artmps?://} }

    def self.resolve_url(platform, key: nil, url: nil)
      case platform
      when *INGEST.keys
        key = key.to_s.strip
        return nil if key.blank? || key.include?("/") || key.include?("?")
        format(INGEST[platform], key: key)
      when "custom"
        candidate = url.to_s.strip
        candidate.match?(%r{\Artmps?://\S+\z}) ? candidate : nil
      end
    end
  end
end

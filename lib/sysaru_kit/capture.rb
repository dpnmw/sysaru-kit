# frozen_string_literal: true

module SysaruKit
  # Capture keys: a way to open the broadcast page in a cookieless browser,
  # so a local switcher (OBS and friends) can be the encoder instead of
  # LiveKit egress.
  #
  # The page has always been a plain LiveKit viewer, subscribe-only and
  # hidden, so rendering it costs a participant connection and nothing else.
  # Egress is billed separately as transcode minutes on top of that, which is
  # the whole cost this avoids: the conversation stays on the free tier and
  # the operator's own machine does the encoding, to whatever RTMP they like.
  #
  # Deliberately NOT the per-stream access key. That one is minted inside
  # BroadcastManager when an egress starts and dies with it, so it cannot
  # authorise a browser that is the alternative to having an egress at all.
  #
  # The key is a bearer credential for the room's audio. It is per room, shown
  # only to admins, and regenerable, which is the revoke.
  module Capture
    class << self
      def key(room_id)
        PluginStore.get(SysaruKit::PLUGIN_NAME, store_key(room_id)).presence
      end

      def ensure_key!(room_id)
        key(room_id) || regenerate!(room_id)
      end

      def regenerate!(room_id)
        value = SecureRandom.urlsafe_base64(24)
        PluginStore.set(SysaruKit::PLUGIN_NAME, store_key(room_id), value)
        value
      end

      def revoke!(room_id)
        PluginStore.remove(SysaruKit::PLUGIN_NAME, store_key(room_id))
      end

      def valid?(room_id, given)
        stored = key(room_id).to_s
        return false if stored.blank? || given.blank?
        ActiveSupport::SecurityUtils.secure_compare(given.to_s, stored)
      end

      # The URL to paste into a browser source. Carries the layout, because a
      # switcher wants to pick one per scene rather than inherit whatever the
      # room last streamed with.
      def url(room, layout: "speaker", key: nil)
        key ||= self.key(room.id)
        return nil if key.blank?

        "#{SysaruKit.broadcast_url(room)}?c=#{CGI.escape(key)}&layout=#{CGI.escape(layout)}"
      end

      private

      def store_key(room_id)
        "capture_key_#{room_id.to_i}"
      end
    end
  end
end

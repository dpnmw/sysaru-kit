# frozen_string_literal: true

module SysaruKit
  # Capture keys: a way to open the broadcast page in a cookieless browser, so
  # a local switcher (OBS and friends) can be the encoder instead of LiveKit
  # egress.
  #
  # The page has always been a plain LiveKit viewer, subscribe-only and
  # hidden, so rendering it costs a participant connection and nothing else.
  # Egress is billed separately as transcode minutes on top, which is the cost
  # this avoids: the conversation stays on the free tier and the operator's
  # own machine encodes, to whatever RTMP they like.
  #
  # Deliberately NOT the per-stream access key. That one is minted inside
  # BroadcastManager when an egress starts and dies with it, so it cannot
  # authorise a browser that is the alternative to having an egress at all.
  #
  # Several keys per room, each named, because the moment two people can
  # stream a room, revoking one must not cut off the other. A key is a bearer
  # credential for the room's audio; revoking is deleting.
  module Capture
    MAX_KEYS_PER_ROOM = 10

    class << self
      # [{ id, name, key, created_at, expires_at }]
      def all(room_id)
        raw = PluginStore.get(SysaruKit::PLUGIN_NAME, store_key(room_id))
        rows = raw.is_a?(Array) ? raw : migrate_legacy(room_id, raw)
        rows.map { |row| row.transform_keys(&:to_s) }
      end

      # Expired keys stay stored so the tab can show what lapsed and when,
      # rather than a row silently vanishing while a switcher goes dark.
      def active(room_id)
        all(room_id).reject { |row| expired?(row) }
      end

      def expired?(row)
        row["expires_at"].present? && Time.parse(row["expires_at"].to_s) <= Time.now
      rescue ArgumentError, TypeError
        false
      end

      def create!(room_id, name:, expires_in_days: nil)
        rows = all(room_id)
        raise Discourse::InvalidParameters if rows.size >= MAX_KEYS_PER_ROOM

        row = {
          "id" => SecureRandom.hex(6),
          "name" => name.to_s.strip.presence || "Capture",
          "key" => SecureRandom.urlsafe_base64(24),
          "created_at" => Time.now.iso8601,
          "expires_at" => expires_at_for(expires_in_days),
        }
        write(room_id, rows + [row])
        row
      end

      def revoke!(room_id, id)
        write(room_id, all(room_id).reject { |row| row["id"] == id.to_s })
      end

      def revoke_all!(room_id)
        PluginStore.remove(SysaruKit::PLUGIN_NAME, store_key(room_id))
      end

      def valid?(room_id, given)
        return false if given.blank?

        active(room_id).any? do |row|
          ActiveSupport::SecurityUtils.secure_compare(given.to_s, row["key"].to_s)
        end
      end

      # The URL to paste into a browser source. Everything a switcher chooses
      # per scene rides in the query string, so one key serves every scene
      # rather than needing one key each.
      def url(room, key, layout: "speaker", scene: "full")
        return nil if key.blank?

        params = { c: key, layout: layout }
        params.merge!(SysaruKit::Scenes.query_for(scene))
        "#{SysaruKit.broadcast_url(room)}?#{params.map { |k, v| "#{k}=#{CGI.escape(v.to_s)}" }.join("&")}"
      end

      # Which capture browsers are actually attached, asked of LiveKit rather
      # than tracked here: the page is a normal participant, so the SFU
      # already knows. Capture and egress share the sk-egress-* identity
      # prefix, so a live Broadcast row is what tells them apart.
      #
      # Returns nil, not [], when LiveKit cannot be reached, so the tab can
      # say "unknown" instead of "nobody is connected".
      def connected(room)
        return nil unless SysaruKit.livekit_configured?

        response =
          SysaruKit::Livekit.post(
            service: "RoomService",
            method: "ListParticipants",
            body: { room: SysaruKit.livekit_room_name(room) },
            grants: { roomAdmin: true, room: SysaruKit.livekit_room_name(room) },
          )
        return nil unless response.status == 200

        participants = JSON.parse(response.body)["participants"] || []
        participants.count { |p| p["identity"].to_s.start_with?("sk-egress-") }
      rescue StandardError => e
        Rails.logger.warn("[sysaru-kit] capture participant check failed: #{e.message}")
        nil
      end

      private

      def write(room_id, rows)
        PluginStore.set(SysaruKit::PLUGIN_NAME, store_key(room_id), rows)
      end

      def expires_at_for(days)
        days = days.to_i
        return nil unless days.positive?
        days.days.from_now.iso8601
      end

      # The first cut stored a bare string under this key. Nothing shipped on
      # it, but an install that tried it keeps working instead of losing a URL
      # somebody already pasted into OBS.
      def migrate_legacy(room_id, raw)
        return [] if raw.blank? || !raw.is_a?(String)

        rows = [
          {
            "id" => SecureRandom.hex(6),
            "name" => "Capture",
            "key" => raw,
            "created_at" => Time.now.iso8601,
            "expires_at" => nil,
          },
        ]
        write(room_id, rows)
        rows
      end

      def store_key(room_id)
        "capture_keys_#{room_id.to_i}"
      end
    end
  end
end

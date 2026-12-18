# frozen_string_literal: true

module SysaruKit
  # Twirp-JSON client for the LiveKit Egress service, the RoomComposite +
  # RTMP subset Live's own EgressClient does not cover (Live records to
  # files; Kit renders a custom page and streams it). Every call returns a
  # structured { ok:, data: | error: } hash and never raises.
  class EgressClient
    ENCODE_LIMITS = {
      width: 320..3840,
      height: 320..3840,
      framerate: 15..60,
      video_bitrate: 500..12_000,
      audio_bitrate: 64..320,
    }.freeze

    class << self
      # Starts a RoomComposite egress whose template is Kit's broadcast page.
      # The base URL carries only the per-stream access key.
      def start_stream(room, rtmp_urls, layout, access_key, encode: nil)
        template_url = SysaruKit.broadcast_url(room)
        template_url += "?k=#{CGI.escape(access_key)}" if access_key.present?

        room_name = SysaruKit.livekit_room_name(room)
        output = { protocol: "RTMP", urls: Array(rtmp_urls) }
        advanced = encoding_options(layout, encode)

        # StartEgress needs LiveKit server 1.13.5 or later. An older server
        # answers that it has no such method, and gets the deprecated call.
        # Any other failure is returned, so one start never makes two streams.
        result =
          request(
            "StartEgress",
            roomName: room_name,
            template: {
              layout: layout,
              customBaseUrl: template_url,
              audioOnly: false,
            },
            outputs: [{ stream: output }],
            advanced: advanced,
          )
        if result[:unknown_method]
          result =
            request(
              "StartRoomCompositeEgress",
              roomName: room_name,
              layout: layout,
              customBaseUrl: template_url,
              audioOnly: false,
              streamOutputs: [output],
              advanced: advanced,
            )
        end
        return result unless result[:ok]

        egress_id = result[:data]["egressId"] || result[:data]["egress_id"]
        egress_id.present? ? { ok: true, egress_id: egress_id, data: result[:data] } :
          { ok: false, error: "no egress id in response" }
      end

      def stop_stream(egress_id)
        request("StopEgress", egressId: egress_id)
      end

      def update_layout(egress_id, layout)
        request("UpdateLayout", egressId: egress_id, layout: layout)
      end

      # Adds and removes RTMP destinations on a running stream.
      def update_stream(egress_id, add: [], remove: [])
        request(
          "UpdateStream",
          egressId: egress_id,
          addOutputUrls: Array(add),
          removeOutputUrls: Array(remove),
        )
      end

      def list(egress_id: nil, room_name: nil, active: nil)
        body = {}
        body[:egressId] = egress_id if egress_id
        body[:roomName] = room_name if room_name
        body[:active] = active unless active.nil?
        request("ListEgress", body)
      end

      # Returns the EgressInfo hash for one egress, or nil when LiveKit no
      # longer lists it (or cannot be reached: the caller decides whether an
      # outage counts as "gone").
      def info(egress_id)
        result = list(egress_id: egress_id)
        return nil unless result[:ok]

        items = result[:data]["items"] || []
        items.find { |i| (i["egressId"] || i["egress_id"]) == egress_id }
      end

      # Global defaults from the config store, overridden per stream by the
      # room's saved encode (the Streams tab's Broadcast Quality card). A
      # vertical layout without an explicit size takes the portrait defaults.
      def encoding_options(layout, overrides = nil)
        encode = Config.section("encode")
        vertical = layout.to_s == "vertical"
        overrides = (overrides || {}).to_h.transform_keys(&:to_s)
        width = overrides["width"].presence || (vertical ? encode["vertical_width"] : encode["width"])
        height = overrides["height"].presence || (vertical ? encode["vertical_height"] : encode["height"])
        encode = encode.merge(overrides.slice("framerate", "video_bitrate", "audio_bitrate").compact_blank)
        {
          width: clamp(width, :width),
          height: clamp(height, :height),
          depth: 24,
          framerate: clamp(encode["framerate"], :framerate),
          videoCodec: "H264_MAIN",
          videoBitrate: clamp(encode["video_bitrate"], :video_bitrate),
          keyFrameInterval: 2,
          audioCodec: "AAC",
          audioBitrate: clamp(encode["audio_bitrate"], :audio_bitrate),
          audioFrequency: 44_100,
        }
      end

      private

      def clamp(value, key)
        range = ENCODE_LIMITS[key]
        Integer(value.to_s, exception: false).to_i.clamp(range.min, range.max)
      end

      def request(method, body)
        unless SysaruKit.livekit_configured?
          return { ok: false, error: I18n.t("sysaru_kit.stream.not_configured") }
        end

        response =
          SysaruKit::Livekit.post(
            service: "Egress",
            method: method,
            body: body,
            grants: {
              roomRecord: true,
            },
          )

        if response.status == 200
          { ok: true, data: JSON.parse(response.body) }
        else
          Rails.logger.warn(
            "[sysaru-kit] egress #{method} failed: HTTP #{response.status} #{response.body.to_s.truncate(300)}",
          )
          {
            ok: false,
            error: I18n.t("sysaru_kit.errors.http_status", status: response.status),
            unknown_method: response.status == 404 && response.body.to_s.include?("bad_route"),
          }
        end
      rescue FinalDestination::SSRFDetector::DisallowedIpError
        {
          ok: false,
          error: I18n.t("sysaru_kit.errors.blocked_address"),
        }
      rescue StandardError => e
        Rails.logger.warn("[sysaru-kit] egress #{method} failed: #{e.class} #{e.message}")
        { ok: false, error: "#{e.class}: #{e.message}" }
      end
    end
  end
end

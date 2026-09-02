# frozen_string_literal: true

module SysaruKit
  # The one place a broadcast starts, stops or ends. sysaru-mic duplicated
  # this across three controllers; here the admin tab, the group-gated user
  # endpoint, the webhook and the reconcile job all call the same methods.
  class BroadcastManager
    class Error < StandardError
      attr_reader :status

      def initialize(message, status: :unprocessable_entity)
        super(message)
        @status = status
      end
    end

    # Egress statuses LiveKit reports once an egress is over.
    FINAL_STATUSES = {
      "EGRESS_COMPLETE" => "completed",
      "EGRESS_FAILED" => "failed",
      "EGRESS_ABORTED" => "aborted",
      "EGRESS_LIMIT_REACHED" => "limit_reached",
    }.freeze

    class << self
      def live_for(room_id)
        Broadcast.live.find_by(room_id: room_id)
      end

      def status(room_id)
        live_for(room_id)&.as_status_json
      end

      def streaming?(room_id)
        Broadcast.live.exists?(room_id: room_id)
      rescue ActiveRecord::StatementInvalid
        false
      end

      def at_capacity?
        Broadcast.live.count >= SiteSetting.sysaru_kit_max_concurrent_streams
      end

      # Starts an egress for `room` and records it. Raises Error with an
      # HTTP status the controllers map straight through.
      def start!(room, urls:, layout:, actor:, encode: nil)
        raise Error.new(I18n.t("sysaru_kit.stream.voice_required"), status: :not_found) unless SysaruKit.voice_enabled?
        raise Error.new(I18n.t("sysaru_kit.stream.not_configured"), status: :service_unavailable) unless SysaruKit.livekit_configured?
        raise Error.new(I18n.t("sysaru_kit.stream.already_live"), status: :conflict) if streaming?(room.id)
        raise Error.new(I18n.t("sysaru_kit.stream.busy"), status: :conflict) if at_capacity?

        urls = normalize_urls(urls)
        raise Error.new(I18n.t("sysaru_kit.stream.missing_url")) if urls.empty?

        LivekitEligibility.ensure!(room, actor)
        unless LivekitEligibility.broadcastable?(room)
          raise Error.new(I18n.t("sysaru_kit.stream.livekit_required"))
        end

        layout = Broadcast::LAYOUTS.include?(layout.to_s) ? layout.to_s : "speaker"
        access_key = SecureRandom.urlsafe_base64(24)

        # The row exists before the egress starts so the broadcast page,
        # which LiveKit fetches immediately, already finds a matching key.
        broadcast =
          Broadcast.create!(
            room_id: room.id,
            layout: layout,
            rtmp_urls: urls,
            access_key: access_key,
            started_by_id: actor&.id,
            started_at: Time.zone.now,
          )

        result = EgressClient.start_stream(room, urls, layout, access_key, encode: encode)
        unless result[:ok]
          broadcast.update!(stopped_at: Time.zone.now, end_reason: "failed", error: result[:error].to_s.truncate(500))
          Rails.logger.error("[sysaru-kit] start failed for room #{room.id}: #{result[:error]}")
          raise Error.new(I18n.t("sysaru_kit.stream.start_failed"), status: :service_unavailable)
        end

        broadcast.update!(egress_id: result[:egress_id])
        broadcast
      end

      def stop!(room, reason: "stopped")
        broadcast = live_for(room.id)
        raise Error.new(I18n.t("sysaru_kit.stream.not_live"), status: :conflict) unless broadcast

        result = EgressClient.stop_stream(broadcast.egress_id)
        Rails.logger.warn("[sysaru-kit] stop egress #{broadcast.egress_id}: #{result[:error]}") unless result[:ok]

        broadcast.update!(stopped_at: Time.zone.now, end_reason: reason)
        broadcast
      end

      def change_layout!(room, layout)
        broadcast = live_for(room.id)
        raise Error.new(I18n.t("sysaru_kit.stream.not_live"), status: :conflict) unless broadcast

        new_layout = Broadcast::LAYOUTS.include?(layout.to_s) ? layout.to_s : "speaker"
        result = EgressClient.update_layout(broadcast.egress_id, new_layout)
        raise Error.new(result[:error].to_s, status: :service_unavailable) unless result[:ok]

        broadcast.update!(layout: new_layout)
        broadcast
      end

      # Called from the Voice webhook (prepended) with the raw EgressInfo.
      # Egresses Kit does not own are ignored, which is also how Voice's
      # RecordingManager ignores ours.
      def handle_egress_ended(egress_info)
        egress_id = egress_info["egress_id"] || egress_info["egressId"]
        return if egress_id.blank?

        broadcast = Broadcast.find_by(egress_id: egress_id)
        return if broadcast.nil? || !broadcast.live?

        finalize!(broadcast, egress_info)
      end

      def finalize!(broadcast, egress_info, reason: nil)
        status = egress_info&.dig("status").to_s
        reason ||= FINAL_STATUSES[status] || "stopped"
        error = egress_info&.dig("error").to_s.presence
        broadcast.update!(stopped_at: Time.zone.now, end_reason: reason, error: error&.truncate(500))
        broadcast
      end

      # Backstop for missed webhooks: asks LiveKit about every live row. A
      # row whose egress has reached a final status is finalized; one that
      # LiveKit no longer lists at all is marked lost once it has been
      # missing for the grace period.
      def reconcile!
        Broadcast.live.find_each do |broadcast|
          info = EgressClient.info(broadcast.egress_id)

          if info.nil?
            grace = SiteSetting.sysaru_kit_lost_egress_grace_minutes.minutes
            next if broadcast.started_at && broadcast.started_at > grace.ago
            next unless SysaruKit.livekit_configured?
            # Only declare it lost when LiveKit answered; an outage keeps
            # the row until the next pass.
            listing = EgressClient.list(active: true)
            next unless listing[:ok]

            finalize!(broadcast, nil, reason: "lost")
            next
          end

          finalize!(broadcast, info) if FINAL_STATUSES.key?(info["status"].to_s)
        end
      end

      def normalize_urls(raw)
        urls = raw.is_a?(Array) ? raw : raw.to_s.split(/[\n,]/)
        urls
          .map { |u| u.to_s.strip }
          .select { |u| u.match?(%r{\Artmps?://\S+\z}) }
          .uniq
          .first(SiteSetting.sysaru_kit_max_destinations)
      end
    end
  end
end

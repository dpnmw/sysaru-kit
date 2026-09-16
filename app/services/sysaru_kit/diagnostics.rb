# frozen_string_literal: true

module SysaruKit
  # The "why does Go Live do nothing" card on the Overview tab: one round
  # trip to the RoomService and one to the Egress service, with latency.
  class Diagnostics
    TIMEOUT_SECONDS = 4

    def self.probe
      unless SysaruKit.voice?
        return { ok: false, error: I18n.t("sysaru_kit.stream.voice_required") }
      end
      unless SysaruKit.livekit_configured?
        return { ok: false, error: I18n.t("sysaru_kit.stream.not_configured") }
      end

      rooms = timed { SysaruKit::Livekit.post(service: "RoomService", method: "ListRooms", body: {}, grants: { roomList: true }, timeout: TIMEOUT_SECONDS) }
      egress = timed { SysaruKit::Livekit.post(service: "Egress", method: "ListEgress", body: { active: true }, grants: { roomRecord: true }, timeout: TIMEOUT_SECONDS) }

      {
        ok: rooms[:ok] && egress[:ok],
        url: SysaruKit.egress_api_url,
        rooms: rooms.merge(count: count(rooms, "rooms")),
        egress: egress.merge(active: count(egress, "items")),
        checked_at: Time.zone.now,
      }
    end

    def self.timed
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      response = yield
      latency = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
      if response.status == 200
        { ok: true, latency_ms: latency, data: JSON.parse(response.body) }
      else
        { ok: false, latency_ms: latency, error: I18n.t("sysaru_kit.errors.http_status", status: response.status) }
      end
    rescue FinalDestination::SSRFDetector::DisallowedIpError
      { ok: false, error: I18n.t("sysaru_kit.errors.blocked_address") }
    rescue StandardError => e
      { ok: false, error: "#{e.class}: #{e.message}" }
    end

    def self.count(result, key)
      result[:ok] ? Array(result[:data][key]).size : nil
    end
  end
end

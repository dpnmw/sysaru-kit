# frozen_string_literal: true

module SysaruKit
  # Kit's own thin LiveKit layer. Voice ships Voice::Livekit::Twirp, but it
  # reads the voice_* settings directly, so honouring the kit override
  # settings means signing and posting here. Same shape as Voice's: JSON
  # Twirp over FinalDestination::HTTP (SSRF-vetted, re-resolved per connect),
  # short-lived admin JWT carrying the grants.
  module Livekit
    TOKEN_TTL = 1.minute
    EGRESS_TOKEN_TTL = 12.hours
    TIMEOUT_SECONDS = 10

    Response = Struct.new(:status, :body)

    def self.post(service:, method:, body:, grants:, timeout: TIMEOUT_SECONDS)
      uri = URI.parse("#{SysaruKit.egress_api_url}/twirp/livekit.#{service}/#{method}")

      response =
        FinalDestination::HTTP.start(
          uri.host,
          uri.port,
          use_ssl: uri.scheme == "https",
          open_timeout: timeout,
          read_timeout: timeout,
          write_timeout: timeout,
        ) do |http|
          http.post(
            uri.request_uri,
            body.to_json,
            {
              "Content-Type" => "application/json",
              "Authorization" => "Bearer #{admin_token(grants)}",
            },
          )
        end

      Response.new(response.code.to_i, response.body)
    end

    def self.admin_token(grants)
      payload = {
        iss: SysaruKit.livekit_api_key,
        exp: TOKEN_TTL.from_now.to_i,
        video: grants,
      }
      JWT.encode(payload, SysaruKit.livekit_api_secret, "HS256")
    end

    # Token for the egress recorder participant that renders the broadcast
    # page. Hidden and subscribe-only, with a NON-numeric identity: Voice
    # parses identities as user ids (client `Number(identity)`, webhook
    # `identity.to_i`, HealthCheck), so a "sk-egress-*" identity is ignored
    # by every Voice code path and never shows up as a ghost participant.
    def self.egress_token(room)
      return nil unless SysaruKit.livekit_configured?

      payload = {
        iss: SysaruKit.livekit_api_key,
        sub: "sk-egress-#{room.slug}-#{SecureRandom.hex(4)}",
        name: "Broadcast",
        exp: EGRESS_TOKEN_TTL.from_now.to_i,
        video: {
          room: SysaruKit.livekit_room_name(room),
          roomJoin: true,
          canSubscribe: true,
          canPublish: false,
          canPublishData: false,
          canUpdateOwnMetadata: false,
          roomCreate: false,
          roomList: false,
          roomAdmin: false,
          roomRecord: false,
          recorder: true,
          hidden: true,
        },
      }
      JWT.encode(payload, SysaruKit.livekit_api_secret, "HS256")
    rescue => e
      Rails.logger.error("[sysaru-kit] egress_token failed: #{e.class} #{e.message}")
      nil
    end
  end
end

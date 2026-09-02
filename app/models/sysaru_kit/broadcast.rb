# frozen_string_literal: true

module SysaruKit
  class Broadcast < ActiveRecord::Base
    self.table_name = "sk_broadcasts"

    LAYOUTS = %w[speaker grid vertical].freeze
    END_REASONS = %w[stopped completed failed aborted limit_reached lost].freeze

    belongs_to :started_by, class_name: "User", optional: true

    scope :live, -> { where(stopped_at: nil).where.not(egress_id: nil) }
    scope :recent, -> { order(id: :desc) }

    validates :room_id, presence: true
    validates :layout, inclusion: { in: LAYOUTS }
    validates :end_reason, inclusion: { in: END_REASONS }, allow_nil: true

    # Every start/stop path (app Go Live, admin, webhook, reconcile) funnels
    # through these columns, so the model is the one place stream-state
    # changes are announced from: in-room clients get a live "stream" event
    # and the directory re-serializes the room (which carries `streaming`).
    after_commit :publish_stream_state, on: %i[create update]

    def live?
      stopped_at.nil? && egress_id.present?
    end

    def rtmp_urls
      JSON.parse(rtmp_urls_json.presence || "[]")
    rescue JSON::ParserError
      []
    end

    def rtmp_urls=(urls)
      self.rtmp_urls_json = Array(urls).to_json
    end

    def duration_seconds
      return nil if started_at.nil?
      ((stopped_at || Time.zone.now) - started_at).to_i
    end

    def room
      ::Voice::Room.find_by(id: room_id)
    end

    def as_status_json
      {
        room_id: room_id,
        live: live?,
        layout: layout,
        started_at: started_at,
        stopped_at: stopped_at,
        end_reason: end_reason,
        error: error,
      }
    end

    private

    def publish_stream_state
      return unless saved_change_to_egress_id? || saved_change_to_stopped_at?
      return unless defined?(::Voice::RoomBroadcaster)

      voice_room = room
      return if voice_room.nil?

      ::Voice::RoomBroadcaster.new(voice_room).publish_room(
        {
          type: "stream",
          live: SysaruKit::Broadcast.live.exists?(room_id: room_id),
          layout: layout,
          started_at: started_at,
        },
      )
      ::Voice::DirectoryBroadcaster.broadcast(action: :updated, room: voice_room)
    rescue => e
      Rails.logger.warn("[sysaru-kit] stream state broadcast failed: #{e.message}")
    end
  end
end

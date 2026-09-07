# frozen_string_literal: true

module SysaruKit
  # The Capture tab: per-room URLs to paste into an external switcher, and the
  # keys behind them.
  #
  # A key is only created when an admin asks for one, so a forum that never
  # opens this tab hands out no credentials. Regenerating is the revoke: the
  # old URL 404s the moment the new key is written.
  class AdminCaptureController < ::Admin::AdminController
    requires_plugin SysaruKit::PLUGIN_NAME

    def index
      rooms = ::Voice::Room.persistent.order(:name)
      live_ids = Broadcast.live.where(room_id: rooms.map(&:id)).pluck(:room_id).to_set

      render json: {
               configured: SysaruKit.livekit_configured?,
               layouts: Broadcast::LAYOUTS,
               rooms:
                 rooms.map do |room|
                   key = SysaruKit::Capture.key(room.id)
                   {
                     id: room.id,
                     name: room.name,
                     slug: room.slug,
                     live: live_ids.include?(room.id),
                     enabled: key.present?,
                     url: key.present? ? SysaruKit::Capture.url(room, key: key) : nil,
                   }
                 end,
             }
    end

    def create
      room = find_room
      SysaruKit::Capture.regenerate!(room.id)
      render json: { id: room.id, enabled: true, url: SysaruKit::Capture.url(room) }
    end

    def destroy
      room = find_room
      SysaruKit::Capture.revoke!(room.id)
      render json: { id: room.id, enabled: false, url: nil }
    end

    private

    def find_room
      ::Voice::Room.find_by(id: params[:room_id]) || raise(Discourse::NotFound)
    end
  end
end

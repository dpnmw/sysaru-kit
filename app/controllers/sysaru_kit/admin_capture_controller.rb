# frozen_string_literal: true

module SysaruKit
  # The Capture tab: per-room keys for an external switcher, the scene URLs
  # built from them, and whether anything is actually attached.
  #
  # Keys are only created when an admin asks, so a forum that never opens this
  # tab hands out no credentials. Deleting a key is the revoke, and it takes
  # effect on the next request.
  class AdminCaptureController < ::Admin::AdminController
    requires_plugin SysaruKit::PLUGIN_NAME

    def index
      rooms = ::Voice::Room.persistent.order(:name)
      live_ids = Broadcast.live.where(room_id: rooms.map(&:id)).pluck(:room_id).to_set

      render json: {
               configured: SysaruKit.livekit_configured?,
               layouts: Broadcast::LAYOUTS,
               scenes: SysaruKit::Scenes.list,
               max_keys: SysaruKit::Capture::MAX_KEYS_PER_ROOM,
               rooms: rooms.map { |room| room_json(room, live: live_ids.include?(room.id)) },
             }
    end

    def create
      room = find_room
      SysaruKit::Capture.create!(
        room.id,
        name: params[:name],
        expires_in_days: params[:expires_in_days],
      )
      render json: room_json(room)
    rescue Discourse::InvalidParameters
      render_json_error(
        "That room already has the maximum of #{SysaruKit::Capture::MAX_KEYS_PER_ROOM} capture keys.",
      )
    end

    def destroy
      room = find_room
      SysaruKit::Capture.revoke!(room.id, params[:id])
      render json: room_json(room)
    end

    private

    def room_json(room, live: nil)
      live = Broadcast.live.exists?(room_id: room.id) if live.nil?

      {
        id: room.id,
        name: room.name,
        slug: room.slug,
        live: live,
        # A room Voice is running peer to peer never reaches the SFU, so a
        # capture browser connects to an empty LiveKit room and renders a
        # stage with nobody on it. Nothing about the capture is wrong in that
        # case and there is no way to tell from the page, so the tab says so.
        livekit: livekit_available?(room),
        transport: (::Voice::ParticipantTracker.pinned_transport(room.id) rescue nil),
        # nil when LiveKit could not be asked, which the tab shows as unknown
        # rather than claiming nobody is connected.
        connected: SysaruKit::Capture.connected(room),
        keys:
          SysaruKit::Capture.all(room.id).map do |row|
            {
              id: row["id"],
              name: row["name"],
              created_at: row["created_at"],
              expires_at: row["expires_at"],
              expired: SysaruKit::Capture.expired?(row),
              # The key itself only leaves the server inside a URL, and only
              # to an admin who is already looking at this page.
              url: SysaruKit::Capture.url(room, row["key"]),
            }
          end,
      }
    end

    def livekit_available?(room)
      ::Voice::Livekit.available_for?(room)
    rescue StandardError
      nil
    end

    def find_room
      ::Voice::Room.find_by(id: params[:room_id]) || raise(Discourse::NotFound)
    end
  end
end

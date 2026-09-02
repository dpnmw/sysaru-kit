# frozen_string_literal: true

module SysaruKit
  # Read-only views of a Voice room's live state, composed from Voice's own
  # service objects (never re-implementing its rules) so upstream churn is
  # absorbed here by a server deploy instead of a page or app release.
  class Roster
    class << self
      def participant_ids(room)
        ::Voice::ParticipantTracker.user_ids(room.id)
      rescue StandardError
        []
      end

      def participant_count(room)
        participant_ids(room).size
      end

      def present?(room, user)
        participant_ids(room).include?(user.id)
      end

      def recording?(room)
        ::Voice::ParticipantTracker.recording(room.id).present?
      rescue StandardError
        false
      end

      # Roster exactly as Voice publishes it on MessageBus: BasicUser plus the
      # tracker metadata (role, is_muted, hand_raised_at, idle_state, ...).
      def full(room, guardian)
        all_metadata = ::Voice::ParticipantTracker.get_all_metadata(room.id)
        ::Voice::ParticipantTracker
          .list(room.id)
          .map do |user|
            BasicUserSerializer
              .new(user, scope: guardian, root: false)
              .as_json
              .merge(all_metadata[user.id] || {})
          end
      end

      # What the broadcast page needs and nothing more: identity (the LiveKit
      # identity is the user id), names, avatar, role, hand. No emails, no
      # ids beyond what LiveKit already exposes to the recorder.
      def for_broadcast(room)
        user_ids = participant_ids(room)
        all_metadata =
          begin
            ::Voice::ParticipantTracker.get_all_metadata(room.id)
          rescue StandardError
            {}
          end
        mod_ids = safe { room.moderator_ids } || []
        speaker_ids =
          safe do
            room.room_memberships.where(role: ::Voice::RoomMembership::ROLE_SPEAKER).pluck(:user_id)
          end || []

        User
          .where(id: user_ids)
          .map do |u|
            meta = all_metadata[u.id] || {}
            {
              identity: u.id.to_s,
              username: u.username,
              name: u.name.presence || u.username,
              avatar_template: u.avatar_template,
              hand_raised: meta[:hand_raised_at].present?,
              muted: meta[:is_muted] == true,
              idle_state: meta[:idle_state],
              role: role_for(room, u.id, mod_ids, speaker_ids),
            }
          end
      end

      def role_for(room, user_id, mod_ids, speaker_ids)
        return "host" if user_id == room.creator_id
        return "mod" if mod_ids.include?(user_id)
        return "speaker" if speaker_ids.include?(user_id)
        nil
      end

      # Recent messages of the room's CURRENT chat session (a Chat::Thread
      # Voice opens per live session). Empty when chat is off or idle.
      def chat_messages(room, limit: 8)
        return [] unless defined?(::Chat::Message) && ::Voice::ChatSession.chat_available?

        state = ::Voice::ChatSession.state(room)
        return [] if state.nil? || state[:thread_id].blank?

        prefix = opener_prefix(room)

        ::Chat::Message
          .where(chat_channel_id: state[:channel_id], thread_id: state[:thread_id], deleted_at: nil)
          .order(created_at: :desc)
          .limit(limit)
          .includes(:user)
          .reverse
          .map { |m| { id: m.id, username: m.user&.username, text: ticker_text(m.message, prefix) } }
      rescue StandardError
        []
      end

      # Voice wraps the message that opens a session's thread as
      # "In #slug::room - <message>" so the thread still reads standalone
      # over in the chat channel. On the broadcast the room is the subject of
      # the whole page, so that wrapper is noise. Rebuilt from the same
      # locale string Voice uses, which keeps it correct in every locale.
      def opener_prefix(room)
        hashtag = "##{room.slug}::#{room_hashtag_type}"
        sentinel = "\u0000"
        ::I18n
          .t("voice.chat.default_thread_opener", room: hashtag, message: sentinel)
          .split(sentinel, 2)
          .first
          .to_s
      rescue StandardError
        ""
      end

      def room_hashtag_type
        ::Voice::RoomHashtagDataSource.type
      rescue StandardError
        "room"
      end

      def ticker_text(raw, prefix)
        text = raw.to_s.gsub(/\s+/, " ").strip
        text = text.delete_prefix(prefix).lstrip if prefix.present?
        # Hashtags are stored in their raw form; the "::type" suffix is
        # markdown plumbing and was never meant to be read on screen.
        text.gsub(/(#\S+?)::[a-z-]+\b/i, '\1').truncate(120)
      end

      private

      def safe
        yield
      rescue StandardError
        nil
      end
    end
  end
end

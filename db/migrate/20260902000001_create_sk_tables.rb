# frozen_string_literal: true

# Sysaru Kit owns four tables, all prefixed sk_. The prefix is the collision
# guard: Discourse Voice owns voice_*, sysaru-vox owns sysaru_vox_*, and the
# retired sysaru-mic owned sm_*. Nothing here references any of those by
# foreign key; room_id is a plain integer pointing at voice_rooms so a room
# deleted on the Voice side never blocks a Kit migration or vice versa.
class CreateSkTables < ActiveRecord::Migration[7.2]
  def change
    create_table :sk_configs do |t|
      t.string :config_type, null: false
      t.string :config_key, null: false
      t.text :config_value, null: false, default: ""
      t.timestamps
    end
    add_index :sk_configs, %i[config_type config_key], unique: true, name: "idx_sk_configs_unique"

    create_table :sk_broadcasts do |t|
      t.integer :room_id, null: false
      t.string :egress_id
      t.string :layout, null: false, default: "speaker"
      t.text :rtmp_urls_json
      # Per-stream secret that gates the anonymous broadcast page. Egress
      # Chrome cannot send auth headers or cookies, so the recorder is let in
      # via a query-string token baked into custom_base_url (LiveKit's
      # documented pattern); every other visitor without the key gets a 404.
      t.string :access_key
      t.integer :started_by_id
      t.datetime :started_at
      t.datetime :stopped_at
      # Why the egress ended, as reported by the LiveKit webhook or the
      # reconcile job: nil while live, then "stopped", "failed", "aborted",
      # "limit_reached", "lost" (egress vanished server side).
      t.string :end_reason
      t.text :error
      t.timestamps
    end
    add_index :sk_broadcasts, :room_id
    add_index :sk_broadcasts, :egress_id

    create_table :sk_schedules do |t|
      t.integer :room_id, null: false
      t.datetime :starts_at, null: false
      t.timestamps
    end
    add_index :sk_schedules, :room_id, unique: true

    # Per-user, per-room saved RTMP destination. The raw URL (which embeds the
    # stream key) is stored server side on first use and never serialized
    # back to any client; the API only ever reports platform presence.
    create_table :sk_stream_destinations do |t|
      t.integer :user_id, null: false
      t.integer :room_id, null: false
      t.string :platform, null: false
      t.string :rtmp_url, null: false
      t.timestamps
    end
    add_index :sk_stream_destinations,
              %i[user_id room_id platform],
              unique: true,
              name: "idx_sk_stream_destinations_owner"
  end
end

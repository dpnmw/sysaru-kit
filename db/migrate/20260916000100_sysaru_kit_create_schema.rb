# frozen_string_literal: true

# The plugin's whole schema in one place.
#
# Every statement is guarded with if_not_exists, so this runs harmlessly on a
# forum that already has the tables from the migrations this replaces, and
# creates them outright on a fresh install.
class SysaruKitCreateSchema < ActiveRecord::Migration[7.2]
  def up
    # One broadcast per go-live. egress_id is LiveKit's handle for the running
    # composite, and it is what the reconcile job matches against.
    create_table :sk_broadcasts, if_not_exists: true do |t|
      t.integer :room_id, null: false
      t.string :egress_id
      t.string :layout, null: false, default: "speaker"
      t.text :rtmp_urls_json
      t.string :access_key
      t.integer :started_by_id
      t.datetime :started_at
      t.datetime :stopped_at
      t.string :end_reason
      t.text :error
      t.timestamps
    end
    add_index :sk_broadcasts, :egress_id, if_not_exists: true
    add_index :sk_broadcasts, :room_id, if_not_exists: true

    # Design, feature and encode settings the admin tabs edit. The model's
    # DEFAULTS constant is the source of truth; these rows only exist so a
    # fresh install has something to pin uploads against.
    create_table :sk_configs, if_not_exists: true do |t|
      t.string :config_type, null: false
      t.string :config_key, null: false
      t.text :config_value, null: false, default: ""
      t.timestamps
    end
    add_index :sk_configs,
              %i[config_type config_key],
              unique: true,
              name: "idx_sk_configs_unique",
              if_not_exists: true

    # At most one upcoming start per room, which the countdown reads.
    create_table :sk_schedules, if_not_exists: true do |t|
      t.integer :room_id, null: false
      t.datetime :starts_at, null: false
      t.timestamps
    end
    add_index :sk_schedules, :room_id, unique: true, if_not_exists: true

    # RTMP targets. The stream key lives inside rtmp_url and is never shown
    # again once saved.
    create_table :sk_stream_destinations, if_not_exists: true do |t|
      t.integer :user_id, null: false
      t.integer :room_id, null: false
      t.string :platform, null: false
      t.string :rtmp_url, null: false
      t.timestamps
    end
    add_index :sk_stream_destinations,
              %i[user_id room_id platform],
              unique: true,
              name: "idx_sk_stream_destinations_owner",
              if_not_exists: true
  end

  def down
    drop_table :sk_stream_destinations, if_exists: true
    drop_table :sk_schedules, if_exists: true
    drop_table :sk_configs, if_exists: true
    drop_table :sk_broadcasts, if_exists: true
  end
end

# frozen_string_literal: true

# Seeds every design, feature and encode key from the model's DEFAULTS
# constant. The constant, not this file, is the source of truth: the admin
# configs controller merges DEFAULTS over stored rows on read and accepts any
# DEFAULTS key on write, so a key added later needs no follow-up migration.
# This seed only exists so a fresh install has rows to pin uploads against.
#
# ON CONFLICT DO NOTHING, so a forum that already has these rows keeps the
# values it has rather than being reset to the defaults.
class SysaruKitSeedDefaults < ActiveRecord::Migration[7.2]
  DEFAULTS = {
    ["design", "accent_color"] => "#d4af37",
    ["design", "background_style"] => "gradient",
    ["design", "background_color_1"] => "#0f172a",
    ["design", "background_color_2"] => "#1e293b",
    ["design", "background_color_3"] => "#043f28",
    ["design", "text_color"] => "#ffffff",
    ["design", "logo_url"] => "",
    ["design", "title_override"] => "",
    ["design", "font_family"] => "Outfit",
    ["design", "background_image_url"] => "",
    ["design", "background_image_vertical_url"] => "",
    ["design", "background_image_opacity"] => "0.06",
    ["design", "cta_background_color"] => "#d4af37",
    ["design", "cta_text_color"] => "#0f172a",
    ["features", "animated_background"] => "true",
    ["features", "show_background_image"] => "false",
    ["features", "show_live_badge"] => "true",
    ["features", "show_listener_count"] => "true",
    ["features", "show_waveforms"] => "true",
    ["features", "show_speaking_rings"] => "true",
    ["features", "show_room_name"] => "true",
    ["features", "show_site_name"] => "true",
    ["features", "show_logo"] => "true",
    ["features", "show_cta"] => "false",
    ["features", "cta_text"] => "Subscribe Now",
    ["features", "hero_speaker_swap"] => "true",
    ["features", "show_chat_ticker"] => "true",
    ["features", "show_recording_badge"] => "true",
    ["features", "show_hand_raised"] => "true",
    ["features", "show_join_toasts"] => "true",
    ["encode", "width"] => "1280",
    ["encode", "height"] => "720",
    ["encode", "vertical_width"] => "1080",
    ["encode", "vertical_height"] => "1920",
    ["encode", "framerate"] => "30",
    ["encode", "video_bitrate"] => "4500",
    ["encode", "audio_bitrate"] => "128",
  }.freeze

  def up
    now = Time.zone.now
    DEFAULTS.each do |(type, key), value|
      execute <<~SQL
        INSERT INTO sk_configs (config_type, config_key, config_value, created_at, updated_at)
        VALUES (#{ActiveRecord::Base.connection.quote(type)},
                #{ActiveRecord::Base.connection.quote(key)},
                #{ActiveRecord::Base.connection.quote(value)},
                #{ActiveRecord::Base.connection.quote(now)},
                #{ActiveRecord::Base.connection.quote(now)})
        ON CONFLICT (config_type, config_key) DO NOTHING
      SQL
    end
  end

  def down
    execute "DELETE FROM sk_configs"
  end
end

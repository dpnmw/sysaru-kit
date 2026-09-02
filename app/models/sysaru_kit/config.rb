# frozen_string_literal: true

module SysaruKit
  # Key/value store for the broadcast page: three sections (design, features,
  # encode), one row per key. DEFAULTS is the schema: reads merge it under the
  # stored rows, writes accept exactly its keys, and the seed migration copies
  # it. Add a key here and it exists everywhere at once.
  class Config < ActiveRecord::Base
    self.table_name = "sk_configs"

    VALID_TYPES = %w[design features encode].freeze

    DEFAULTS = {
      "design" => {
        "accent_color" => "#d4af37",
        "background_style" => "gradient",
        "background_color_1" => "#0f172a",
        "background_color_2" => "#1e293b",
        "background_color_3" => "#043f28",
        "text_color" => "#ffffff",
        "logo_url" => "",
        "title_override" => "",
        "font_family" => "Outfit",
        "background_image_url" => "",
        "background_image_vertical_url" => "",
        "background_image_opacity" => "0.06",
        "cta_background_color" => "#d4af37",
        "cta_text_color" => "#0f172a",
      },
      "features" => {
        "animated_background" => "true",
        "show_background_image" => "false",
        "show_live_badge" => "true",
        "show_listener_count" => "true",
        "show_waveforms" => "true",
        "show_speaking_rings" => "true",
        "show_room_name" => "true",
        "show_site_name" => "true",
        "show_logo" => "true",
        "show_cta" => "false",
        "cta_text" => "Subscribe Now",
        "cta_url" => "",
        "hero_speaker_swap" => "true",
        "show_chat_ticker" => "true",
        "show_recording_badge" => "true",
        "show_hand_raised" => "true",
        "show_join_toasts" => "true",
      },
      "encode" => {
        "width" => "1280",
        "height" => "720",
        "vertical_width" => "1080",
        "vertical_height" => "1920",
        "framerate" => "30",
        "video_bitrate" => "4500",
        "audio_bitrate" => "128",
      },
    }.freeze

    MAX_VALUE_LENGTH = 10_000

    validates :config_type, presence: true, inclusion: { in: VALID_TYPES }
    validates :config_key, presence: true
    validates :config_key, uniqueness: { scope: :config_type }

    scope :for_type, ->(type) { where(config_type: type) }

    def self.known_key?(type, key)
      DEFAULTS.fetch(type.to_s, {}).key?(key.to_s)
    end

    def self.value(type, key)
      stored = where(config_type: type, config_key: key).pick(:config_value)
      stored.nil? ? DEFAULTS.dig(type.to_s, key.to_s) : stored
    end

    # Defaults first, stored rows on top, so a key added to DEFAULTS after
    # the seed migration ran still reads with its default.
    def self.section(type)
      DEFAULTS.fetch(type.to_s, {}).merge(for_type(type).pluck(:config_key, :config_value).to_h)
    end

    def self.write(type, key, value)
      record = find_or_initialize_by(config_type: type.to_s, config_key: key.to_s)
      record.config_value = value.to_s.slice(0, MAX_VALUE_LENGTH)
      record.save
      record
    end
  end
end

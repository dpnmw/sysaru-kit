# frozen_string_literal: true

module SysaruKit
  # Everything the broadcast page needs, as one JSON-safe hash. Built server
  # side per render so the page itself stays a dumb template: design tokens,
  # feature switches, the room's identity, and the timing the countdown and
  # ON AIR timer key off.
  class PageConfig
    TRUTHY = %w[true t 1 yes on].freeze
    DEFAULT_OPACITY = 0.06

    def self.build(room, layout, broadcast: nil, schedule: nil, overrides: nil)
      design = Config.section("design")
      features = Config.section("features")
      live = broadcast || Broadcast.live.find_by(room_id: room.id)
      upcoming = schedule || Schedule.find_by(room_id: room.id)

      # Vertical broadcasts automatically take the portrait image when one is
      # uploaded; otherwise every layout shares the landscape image.
      background_image =
        if layout.to_s == "vertical"
          design["background_image_vertical_url"].presence || design["background_image_url"]
        else
          design["background_image_url"]
        end
      background_image = public_image_url(background_image)
      logo_url = public_image_url(design["logo_url"])

      {
        layout: layout,
        broadcast_started_at: live&.started_at&.to_i,
        scheduled_at: upcoming && upcoming.starts_at.future? ? upcoming.starts_at.to_i : nil,
        room: {
          id: room.id,
          slug: room.slug,
          name: design["title_override"].presence || room.name,
        },
        site_name: SiteSetting.title,
        design: {
          accent_color: color(design["accent_color"], "#d4af37"),
          background_style: design["background_style"].presence || "gradient",
          background_colors: [
            color(design["background_color_1"], "#0f172a"),
            color(design["background_color_2"], "#1e293b"),
            color(design["background_color_3"], "#043f28"),
          ],
          text_color: color(design["text_color"], "#ffffff"),
          logo_url: logo_url.to_s,
          font_family: font(design["font_family"]),
          background_image_url: background_image.to_s,
          background_image_opacity: image_opacity(design["background_image_opacity"]),
          cta_background_color:
            color(design["cta_background_color"], color(design["accent_color"], "#d4af37")),
          cta_text_color: color(design["cta_text_color"], "#0f172a"),
        },
        transparent: overrides&.dig(:transparent) ? true : false,
        features: apply_overrides({
          animated_background: truthy?(features["animated_background"]),
          background_image: truthy?(features["show_background_image"]) && background_image.present?,
          live_badge: truthy?(features["show_live_badge"]),
          listener_count: truthy?(features["show_listener_count"]),
          waveforms: truthy?(features["show_waveforms"]),
          speaking_rings: truthy?(features["show_speaking_rings"]),
          room_name: truthy?(features["show_room_name"]),
          site_name: truthy?(features["show_site_name"]),
          logo: truthy?(features["show_logo"]) && logo_url.present?,
          hero_speaker_swap: truthy?(features["hero_speaker_swap"]),
          # A text banner, not a link: the page is captured as video, so
          # nothing on it can be clicked. Write the destination into the text
          # if viewers need to know where to go.
          cta: truthy?(features["show_cta"]) && features["cta_text"].present?,
          cta_text: features["cta_text"].to_s,
          chat_ticker: truthy?(features["show_chat_ticker"]),
          recording_badge: truthy?(features["show_recording_badge"]),
          hand_raised: truthy?(features["show_hand_raised"]),
          join_toasts: truthy?(features["show_join_toasts"]),
        }, overrides),
      }
    end

    # Scenes subtract, never add. An element the plugin config has switched
    # off stays off however a capture URL asks for it, so a scene cannot
    # reveal something an admin deliberately hid.
    def self.apply_overrides(features, overrides)
      return features if overrides.blank?

      keep = overrides[:only]
      hide = overrides[:hide]
      return features if keep.blank? && hide.blank?

      features.each_with_object({}) do |(key, value), out|
        name = key.to_s
        # cta_text rides along with the cta flag and is not a toggle itself.
        if !SysaruKit::Scenes::ALL.include?(name)
          out[key] = value
          next
        end

        out[key] =
          if keep.present?
            value && keep.include?(name)
          else
            value && !hide.include?(name)
          end
      end
    end

    def self.truthy?(value)
      TRUTHY.include?(value.to_s.downcase)
    end

    # Uploads on S3/R2 are stored with the raw storage-endpoint URL, which is
    # not publicly reachable; cdn_url swaps in the configured s3_cdn_url
    # (no-op for local storage). Relative upload paths become absolute so the
    # page renders the same from the egress host as from the admin preview.
    def self.public_image_url(url)
      return "" if url.blank?
      resolved = Discourse.store.cdn_url(url.to_s)
      resolved = UrlHelper.absolute(resolved) if resolved.start_with?("/")
      resolved
    end

    # Every value below is interpolated into inline CSS on the page, so each
    # one is validated to a strict shape rather than escaped.
    def self.color(value, fallback)
      v = value.to_s.strip
      v.match?(/\A#(\h{3}|\h{4}|\h{6}|\h{8})\z/) ? v : fallback
    end

    def self.font(value)
      v = value.to_s.strip.gsub(/[^A-Za-z0-9 ]/, "").squeeze(" ")
      v.presence || "Outfit"
    end

    def self.image_opacity(value)
      Float(value.to_s).clamp(0.0, 1.0)
    rescue ArgumentError, TypeError
      DEFAULT_OPACITY
    end
  end
end

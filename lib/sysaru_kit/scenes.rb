# frozen_string_literal: true

module SysaruKit
  # Named element sets for capture URLs.
  #
  # A local switcher does not want one full-frame picture; it wants several
  # transparent layers it can stack and position itself. Every element on the
  # broadcast page is already a boolean in PageConfig's features hash, so a
  # scene is just a list of the ones to keep, plus whether the background is
  # painted at all.
  #
  # Scenes only ever REMOVE things. A feature switched off in the plugin's own
  # config stays off whatever scene asks for, so a scene can never turn on
  # something an admin has deliberately hidden.
  module Scenes
    # Every element PageConfig knows about, so "only" can be expressed as a
    # keep-list without silently missing a feature added later.
    ALL = %w[
      animated_background
      background_image
      live_badge
      listener_count
      waveforms
      speaking_rings
      room_name
      site_name
      logo
      hero_speaker_swap
      cta
      chat_ticker
      recording_badge
      hand_raised
      join_toasts
    ].freeze

    DEFINITIONS = {
      "full" => {
        label: "Full stage",
        description: "Everything, on your background. What egress would send.",
        transparent: false,
        keep: nil, # nil means "whatever the plugin config says"
      },
      "speakers" => {
        label: "Speakers only",
        description:
          "Participant tiles on transparency, so you can lay them over your own scene.",
        transparent: true,
        keep: %w[waveforms speaking_rings hand_raised hero_speaker_swap],
      },
      "ticker" => {
        label: "Chat ticker",
        description: "The chat strip alone, for a lower third.",
        transparent: true,
        keep: %w[chat_ticker],
      },
      "branding" => {
        label: "Branding bar",
        description:
          "Logo, names and the live badge, with no participants. An overlay for any shot.",
        transparent: true,
        keep: %w[logo room_name site_name live_badge listener_count recording_badge],
      },
    }.freeze

    class << self
      def names
        DEFINITIONS.keys
      end

      def valid?(name)
        DEFINITIONS.key?(name.to_s)
      end

      def find(name)
        DEFINITIONS[name.to_s] || DEFINITIONS["full"]
      end

      # keep and transparent ride along so the tab can rebuild a URL for any
      # scene client side, from one key, without a round trip per scene.
      def list
        DEFINITIONS.map do |name, scene|
          {
            name: name,
            label: scene[:label],
            description: scene[:description],
            transparent: scene[:transparent],
            keep: scene[:keep],
          }
        end
      end

      # The query params a scene adds to a capture URL. Kept explicit rather
      # than a single scene= param so a switcher can hand-edit one element
      # back in without needing a scene that matches.
      def query_for(name)
        scene = find(name)
        params = {}
        params[:bg] = "transparent" if scene[:transparent]
        params[:only] = scene[:keep].join(",") if scene[:keep]
        params
      end

      # Reads the params back off a request. `only` wins over `hide` when both
      # are sent, because it is the more specific instruction.
      def overrides_from(params)
        only = split(params[:only])
        hide = split(params[:hide])

        {
          transparent: params[:bg].to_s == "transparent",
          only: only.presence,
          hide: hide.presence,
        }
      end

      private

      def split(value)
        value.to_s.split(",").map(&:strip).select { |k| ALL.include?(k) }
      end
    end
  end
end

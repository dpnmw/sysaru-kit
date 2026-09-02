# frozen_string_literal: true

module SysaruKit
  class AdminConfigsController < ::Admin::AdminController
    requires_plugin SysaruKit::PLUGIN_NAME

    before_action :ensure_valid_type

    def show
      section = Config.section(@type)
      render json: { configs: section.keys.sort.map { |k| { key: k, value: section[k] } } }
    end

    # Accepts any key the model's DEFAULTS knows for this section, creating
    # the row when the seed predates the key. Unknown keys are reported, not
    # silently dropped, so a stale admin bundle shows up as an error rather
    # than a mystery.
    def bulk_update
      errors = []

      (params[:configs] || {}).each do |key, value|
        key_str = key.to_s
        unless Config.known_key?(@type, key_str)
          errors << "#{key_str}: unknown config key"
          next
        end

        record = Config.write(@type, key_str, value)
        errors << "#{key_str}: #{record.errors.full_messages.join(", ")}" if record.errors.any?
      end

      if errors.any?
        render json: { errors: errors }, status: :unprocessable_entity
      else
        render json: { success: "OK" }
      end
    end

    private

    def ensure_valid_type
      @type = params[:config_type].to_s
      raise Discourse::NotFound unless Config::VALID_TYPES.include?(@type)
    end
  end
end

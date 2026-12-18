# frozen_string_literal: true

module SysaruKit
  # Uploads made from the Design tab are not referenced by any post, so
  # Discourse's orphan-upload cleanup would tombstone them. Pinning creates an
  # UploadReference against the sk_configs row that stores the URL, alongside
  # the register_upload_in_use hook in plugin.rb.
  class AdminUploadsController < ::Admin::AdminController
    requires_plugin SysaruKit::PLUGIN_NAME

    ALLOWED_KEYS = %w[background_image_url background_image_vertical_url logo_url].freeze

    def pin
      upload = Upload.find(params[:upload_id])
      key = params[:config_key].to_s
      raise Discourse::InvalidParameters, :config_key unless ALLOWED_KEYS.include?(key)

      # Ensure the row exists even when the key postdates the seed migration.
      row = Config.find_by(config_type: "design", config_key: key) || Config.write("design", key, "")

      UploadReference.ensure_exist!(upload_ids: [upload.id], target: row)
      render json: { success: true, upload_id: upload.id }
    end
  end
end

# frozen_string_literal: true

module SysaruKit
  class Engine < ::Rails::Engine
    isolate_namespace SysaruKit
    engine_name SysaruKit::PLUGIN_NAME
  end
end

# frozen_string_literal: true

module Automation
  class Engine < ::Rails::Engine
    isolate_namespace Automation

    initializer "automation.assets.precompile" do |app|
      if app.config.respond_to?(:assets) && app.config.assets
        app.config.assets.precompile += %w[automation_manifest.js automation/application.css automation/application.js]
      end
    end

    initializer "automation.actions" do
      config.to_prepare do
        Automation::Action.register("call_service", Automation::Actions::CallService)
      end
    end
  end
end

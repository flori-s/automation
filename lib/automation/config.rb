# frozen_string_literal: true

module Automation
  class Config
    # Tenant names, or a callable that returns them.
    # Leave unset when the app has a single database.
    attr_accessor :tenant_names

    # Callable that runs a block inside a tenant: tenant_switch.call(name) { ... }
    attr_accessor :tenant_switch

    # Callable invoked when one tenant fails: on_tenant_error.call(error, tenant)
    # The sweep continues with the remaining tenants.
    attr_accessor :on_tenant_error

    # Callable invoked on runtime errors: on_error.call(message, error)
    attr_accessor :on_error

    # How many target records to schedule per SyncTargetsJob. Default 500.
    attr_accessor :sync_batch_size

    # ActiveJob queue for SyncTargetsJob. Default "automation_sync".
    attr_accessor :sync_queue

    def initialize
      @sync_batch_size = 500
      @sync_queue = "automation_sync"
    end

    def each_tenant
      names = resolve_tenant_names
      if names.empty?
        Automation.log("[Automation::Sweep] tenants=current")
        yield nil
        return
      end

      raise ArgumentError, "Automation tenant_switch is required when tenant_names is set" if tenant_switch.nil?

      Automation.log("[Automation::Sweep] tenants=#{names.size}")
      names.each do |tenant|
        tenant_switch.call(tenant) { yield tenant }
      rescue StandardError => e
        report_tenant_error(e, tenant)
      end
    end

    def report_error(message, error = nil)
      if on_error
        on_error.call(message, error)
      elsif defined?(Rails) && Rails.respond_to?(:logger) && Rails.logger
        detail = error ? "#{error.class}: #{error.message}" : nil
        Rails.logger.error([message, detail].compact.join(" "))
      end
    end

    private

    def resolve_tenant_names
      names = tenant_names.respond_to?(:call) ? tenant_names.call : tenant_names
      Array(names).compact
    end

    def report_tenant_error(error, tenant)
      Automation.log("[Automation::Sweep] tenant=#{tenant} failed #{error.class}: #{error.message}", level: :error)
      if on_tenant_error
        on_tenant_error.call(error, tenant)
      else
        report_error("Automation sweep for #{tenant} failed", error)
      end
    end
  end
end

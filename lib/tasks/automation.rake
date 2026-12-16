# frozen_string_literal: true

namespace :automation do
  desc "Run due automation jobs, once per configured tenant"
  task sweep: :environment do
    $stdout.sync = true
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    tenants = 0
    Automation.log("[Automation::Sweep] starting")
    Automation.each_tenant do |tenant|
      tenants += 1
      Automation::Sweep.call(tenant: tenant)
    end
    elapsed_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
    Automation.log("[Automation::Sweep] finished tenants=#{tenants} elapsed_ms=#{elapsed_ms}")
  end
end

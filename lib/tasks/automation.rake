# frozen_string_literal: true

namespace :automation do
  desc "Run due automation jobs, once per configured tenant"
  task sweep: :environment do
    Automation.each_tenant do |tenant|
      Automation::Sweep.call(tenant: tenant)
    end
  end
end

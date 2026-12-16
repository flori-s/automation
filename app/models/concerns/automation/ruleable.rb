# frozen_string_literal: true

module Automation
  # Include on a settings/config model. JSON is imported once; after that
  # this updates the Automation::Rule row on save.
  #
  #   class IdentificationExpiryConfig < ApplicationRecord
  #     include Automation::Ruleable
  #
  #     automation_rule "identification_expiry" do |record|
  #       {
  #         enabled: record.enabled?,
  #         trigger: { "offset" => { "days" => -record.advance_days } }
  #       }
  #     end
  #   end
  module Ruleable
    extend ActiveSupport::Concern

    included do
      class_attribute :automation_rule_key, instance_accessor: false
      class_attribute :automation_rule_presets, instance_accessor: false
      after_commit :sync_automation_rule, on: %i[create update]
    end

    class_methods do
      def automation_rule(key, &block)
        self.automation_rule_key = key.to_s
        self.automation_rule_presets = block
      end

      def sync_automation_rule
        (first || new).sync_automation_rule
      end
    end

    def sync_automation_rule
      key = self.class.automation_rule_key
      return if key.blank? || self.class.automation_rule_presets.nil?

      attributes = self.class.instance_exec(self, &self.class.automation_rule_presets)
      Automation::RuleImporter.update(key, attributes)
    rescue StandardError => e
      Automation.report_error("Automation rule sync failed for #{self.class.name} #{key}", e)
    end
  end
end

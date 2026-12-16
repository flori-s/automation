# frozen_string_literal: true

module Automation
  class RuleImporter
    UPDATABLE = %w[name target_type enabled trigger action cancel_conditions].freeze

    def initialize(json)
      @json = json.is_a?(String) ? JSON.parse(json) : json
    end

    def process
      rule = Rule.where(key: data.fetch("key")).first_or_initialize
      rule.assign_attributes(attributes)
      rule.save!
      self.class.sync_targets(rule)
      rule
    end

    def self.update(key, attributes = {})
      rule = Rule.find_by(key: key.to_s)
      return if rule.nil?

      attrs = (attributes || {}).deep_stringify_keys
      attrs["trigger"] = merge_json(rule.trigger, attrs["trigger"]) if attrs.key?("trigger")
      attrs["action"] = merge_json(rule.action, attrs["action"]) if attrs.key?("action")
      attrs["cancel_conditions"] = merge_json(rule.cancel_conditions, attrs["cancel_conditions"]) if attrs.key?("cancel_conditions")

      rule.assign_attributes(attrs.slice(*UPDATABLE))
      return rule unless rule.changed?

      rule.save!
      sync_targets(rule)
      rule
    end

    def self.sync_targets(rule)
      klass = rule.target_type.safe_constantize
      if rule.enabled? && klass
        klass.find_each { |record| Automation::Scheduler.sync(record) }
      else
        Job.pending.where(automation_rule_id: rule.id).update_all(status: "cancelled", updated_at: Time.current)
      end
    end

    def self.export(rule)
      {
        "key" => rule.key,
        "name" => rule.name,
        "target_type" => rule.target_type,
        "enabled" => rule.enabled,
        "trigger" => rule.trigger,
        "action" => rule.action,
        "cancel_conditions" => rule.cancel_conditions
      }
    end

    def self.merge_json(current, incoming)
      (current || {}).deep_stringify_keys.deep_merge((incoming || {}).deep_stringify_keys)
    end
    private_class_method :merge_json

    private

    attr_reader :json

    def data
      @data ||= (json["automation_rule"] || json).stringify_keys
    end

    def attributes
      {
        name: data.fetch("name"),
        target_type: data.fetch("target_type"),
        enabled: data.fetch("enabled", true),
        trigger: data.fetch("trigger"),
        action: data.fetch("action"),
        cancel_conditions: data["cancel_conditions"] || {}
      }
    end
  end
end

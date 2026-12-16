# frozen_string_literal: true

module Automation
  class SyncTargetsJob < ActiveJob::Base
    queue_as { Automation.config.sync_queue }

    def perform(rule_id, after_id = 0)
      rule = Rule.find_by(id: rule_id)
      return if rule.nil? || !rule.enabled?

      klass = rule.target_type.safe_constantize
      return if klass.nil?

      records = next_batch(klass, rule, after_id)
      return if records.empty?

      records.each { |record| Scheduler.sync(record, rule: rule) }
      return if records.size < Automation.config.sync_batch_size

      self.class.perform_later(rule_id, records.last.id)
    end

    private

    def next_batch(klass, rule, after_id)
      trigger = Trigger.for(rule.trigger)
      scope = trigger.respond_to?(:candidate_scope) ? trigger.candidate_scope(klass) : klass.all
      scope.where(klass.arel_table[:id].gt(after_id))
           .order(:id)
           .limit(Automation.config.sync_batch_size)
           .to_a
    end
  end
end

# frozen_string_literal: true

module Automation
  class Executor
    MAX_ATTEMPTS = 5

    def self.call(job)
      new(job).call
    end

    def initialize(job)
      @job = job
    end

    def call
      return unless job.running?

      record = job.target
      rule = job.rule
      if (reason = cancel_reason(record, rule))
        job.update!(status: "cancelled")
        log "cancelled reason=#{reason}"
        return
      end

      context = Automation::Context.new(record: record, rule: rule, job: job)
      Automation::Action.dispatch(rule.action, context)
      job.update!(status: "completed", executed_at: Time.current, error_message: nil)
      log "completed"
    rescue StandardError => e
      fail_job(e)
    end

    private

    attr_reader :job

    def cancel_reason(record, rule)
      return "missing_target" if record.nil?
      return "missing_rule" if rule.nil?
      return "rule_disabled" unless rule.enabled?
      return "cancel_conditions" if FieldMatch.matches?(record, rule.cancel_conditions)

      trigger = Automation::Trigger.for(rule.trigger)
      return "trigger_conditions" unless trigger.conditions_met?(record)

      nil
    end

    def fail_job(error)
      attempts = job.attempts.to_i + 1
      status = attempts >= MAX_ATTEMPTS ? "failed" : "pending"
      job.update!(
        status: status,
        attempts: attempts,
        error_message: error.message.to_s.truncate(10_000)
      )
      log "failed attempts=#{attempts} status=#{status} error=#{error.class}: #{error.message}", level: :error
      Automation.report_error("Automation job #{job.id} failed", error)
    end

    def log(message, level: :info)
      Automation.logger.public_send(level, "#{prefix} #{message}")
    end

    def prefix
      "[Automation::Executor] job=#{job.id} rule=#{job.rule&.key} target=#{job.target_type}##{job.target_id}"
    end
  end
end

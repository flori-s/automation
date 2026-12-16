# frozen_string_literal: true

module Automation
  class Sweep
    STALE_AFTER = 1.hour

    def self.call(tenant: nil)
      new(tenant: tenant).call
    end

    def initialize(tenant: nil)
      @tenant = tenant
    end

    def call
      started = monotonic_time
      log "start"
      released = release_stale_claims
      log "released_stale_claims=#{released}" if released.positive?

      due = Job.due
      due_count = due.count
      log "due_jobs=#{due_count}"
      due.find_each { |job| claim_and_run(job) }
      elapsed_ms = ((monotonic_time - started) * 1000).round
      log "done due_jobs=#{due_count} elapsed_ms=#{elapsed_ms}"
    end

    private

    def release_stale_claims
      Job.running.where("updated_at < ?", STALE_AFTER.ago)
         .update_all(status: "pending", updated_at: Time.current)
    end

    def claim_and_run(job)
      claimed = Job.where(id: job.id, status: "pending").update_all(
        status: "running",
        updated_at: Time.current
      )
      unless claimed == 1
        log "job=#{job.id} skipped already_claimed"
        return
      end

      Automation::Executor.call(job.reload)
    rescue StandardError => e
      log "job=#{job.id} error #{e.class}: #{e.message}", level: :error
      Automation.report_error("Automation sweep failed for job #{job.id}", e)
    end

    def log(message, level: :info)
      Automation.logger.public_send(level, "#{prefix} #{message}")
    end

    def prefix
      @tenant.present? ? "[Automation::Sweep tenant=#{@tenant}]" : "[Automation::Sweep]"
    end

    def monotonic_time
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end
  end
end

# frozen_string_literal: true

require "test_helper"

class SyncTargetsJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  def sample_json(overrides = {})
    {
      "key" => "widget_expiry",
      "name" => "Widget expiry",
      "target_type" => "Widget",
      "enabled" => false,
      "trigger" => {
        "type" => "relative_date",
        "anchor" => "expires_on",
        "offset" => { "days" => -30 }
      },
      "action" => {
        "type" => "call_service",
        "params" => { "service" => "WidgetReminder" }
      },
      "cancel_conditions" => {}
    }.merge(overrides)
  end

  setup do
    ActiveJob::Base.queue_adapter = :test
  end

  def drain_sync_jobs
    while enqueued_jobs.any? { |job| job[:job] == Automation::SyncTargetsJob }
      perform_enqueued_jobs only: Automation::SyncTargetsJob
    end
  end

  test "enabling a rule enqueues batched scheduling instead of walking inline" do
    past = Widget.create!(expires_on: Date.current - 1, active: true)
    future = Widget.create!(expires_on: Date.current + 60, active: true)
    Automation::RuleImporter.new(sample_json).process

    assert_no_enqueued_jobs only: Automation::SyncTargetsJob
    assert_empty Automation::Job.pending.where(target: past)
    assert_empty Automation::Job.pending.where(target: future)

    assert_enqueued_with(job: Automation::SyncTargetsJob) do
      Automation::RuleImporter.update("widget_expiry", enabled: true)
    end

    drain_sync_jobs

    assert_empty Automation::Job.pending.where(target: past)
    assert Automation::Job.pending.where(target: future).exists?
  end

  test "batches continue until every candidate is scheduled" do
    Automation.config.sync_batch_size = 1
    first = Widget.create!(expires_on: Date.current + 40, active: true)
    second = Widget.create!(expires_on: Date.current + 50, active: true)
    Automation::RuleImporter.new(sample_json.merge("enabled" => true)).process

    drain_sync_jobs

    assert Automation::Job.pending.where(target: first).exists?
    assert Automation::Job.pending.where(target: second).exists?
  end

  test "disabling a rule cancels pending jobs without enqueueing a scan" do
    Automation::RuleImporter.new(sample_json.merge("enabled" => true)).process
    widget = Widget.create!(expires_on: Date.current + 60, active: true)
    drain_sync_jobs
    assert Automation::Job.pending.where(target: widget).exists?

    assert_no_enqueued_jobs only: Automation::SyncTargetsJob do
      Automation::RuleImporter.update("widget_expiry", enabled: false)
    end

    assert_empty Automation::Job.pending.where(target: widget)
    assert Automation::Job.cancelled.where(target: widget).exists?
  end
end

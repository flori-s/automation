# frozen_string_literal: true

require "test_helper"

class SchedulerAndSweepTest < ActiveSupport::TestCase
  def create_rule
    Automation::RuleImporter.new(
      "key" => "widget_expiry",
      "name" => "Widget expiry",
      "target_type" => "Widget",
      "enabled" => true,
      "trigger" => {
        "type" => "relative_date",
        "anchor" => "expires_on",
        "offset" => { "days" => -30 },
        "conditions" => { "active" => true }
      },
      "action" => {
        "type" => "call_service",
        "params" => { "service" => "WidgetReminder" }
      },
      "cancel_conditions" => { "active" => false }
    ).process
  end

  def jobs_for(widget)
    Automation::Job.where(target: widget)
  end

  def capture_logs
    io = StringIO.new
    logger = Logger.new(io)
    logger.formatter = ->(_severity, _time, _progname, msg) { "#{msg}\n" }
    previous = Automation.logger
    Automation.logger = logger
    yield
    io.string
  ensure
    Automation.logger = previous
  end

  test "schedules a job 30 days before the anchor date" do
    rule = create_rule
    expires_on = Date.current + 60

    widget = Widget.create!(expires_on: expires_on, active: true)
    job = jobs_for(widget).pending.first

    assert_equal 1, jobs_for(widget).pending.count
    expected = Time.zone.local((expires_on - 30).year, (expires_on - 30).month, (expires_on - 30).day)
    assert_equal expected, job.run_at
    assert_equal rule, job.rule
  end

  test "cancels the pending job when cancel conditions match" do
    create_rule
    widget = Widget.create!(expires_on: Date.current + 60, active: true)

    widget.update!(active: false)

    assert_empty jobs_for(widget).pending
    assert jobs_for(widget).cancelled.exists?
  end

  test "sweep calls the allow-listed service when the job is due" do
    create_rule
    widget = Widget.create!(expires_on: Date.current + 10, active: true)

    Automation::Sweep.call

    assert_equal [widget.id], WidgetReminder.calls
    assert jobs_for(widget).first.completed?
  end

  test "sweep logs due jobs and completed outcomes" do
    create_rule
    widget = Widget.create!(expires_on: Date.current + 10, active: true)
    job = jobs_for(widget).pending.first
    logs = capture_logs { Automation::Sweep.call(tenant: "acme") }

    assert_match "[Automation::Sweep tenant=acme] start", logs
    assert_match "[Automation::Sweep tenant=acme] due_jobs=1", logs
    assert_match(
      "[Automation::Executor] job=#{job.id} rule=widget_expiry target=Widget##{widget.id} completed",
      logs
    )
    assert_match(/\[Automation::Sweep tenant=acme\] done due_jobs=1 elapsed_ms=\d+/, logs)
  end

  test "sweep logs when there is nothing due" do
    logs = capture_logs { Automation::Sweep.call }

    assert_match "[Automation::Sweep] start", logs
    assert_match "[Automation::Sweep] due_jobs=0", logs
    refute_match "released_stale_claims", logs
  end

  test "sweep logs cancel reason when cancel conditions match" do
    create_rule
    widget = Widget.create!(expires_on: Date.current + 10, active: true)
    job = jobs_for(widget).pending.first
    widget.update_columns(active: false)

    logs = capture_logs { Automation::Sweep.call }

    assert job.reload.cancelled?
    assert_empty WidgetReminder.calls
    assert_match(
      "[Automation::Executor] job=#{job.id} rule=widget_expiry target=Widget##{widget.id} cancelled reason=cancel_conditions",
      logs
    )
  end

  test "sweep logs released stale claims then runs the job" do
    create_rule
    widget = Widget.create!(expires_on: Date.current + 10, active: true)
    job = jobs_for(widget).pending.first
    job.update_columns(status: "running", updated_at: 2.hours.ago)

    logs = capture_logs { Automation::Sweep.call }

    assert_match "[Automation::Sweep] released_stale_claims=1", logs
    assert jobs_for(widget).first.completed?
  end

  test "log path is rails-automation_<env>.log" do
    expected = Rails.root.join("log", "rails-automation_test.log").to_s
    assert_equal expected, Automation::Logger.log_path
    assert_equal expected, Automation.log_path
  end

  test "on_error is used instead of a hardcoded reporter" do
    errors = []
    Automation.configure { |config| config.on_error = ->(message, error) { errors << [message, error] } }
    Automation.report_error("boom", RuntimeError.new("nope"))

    assert_equal 1, errors.size
    assert_equal "boom", errors.first[0]
    assert_instance_of RuntimeError, errors.first[1]
  end
end

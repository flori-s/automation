# frozen_string_literal: true

require "test_helper"

class RuleableTest < ActiveSupport::TestCase
  def sample_json
    {
      "key" => "sample_rule",
      "name" => "Sample rule",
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
    }
  end

  setup do
    Automation::RuleImporter.new(sample_json).process
  end

  test "saving a ruleable record updates the rule" do
    WidgetSetting.create!(enabled: true, advance_days: 14)

    rule = Automation::Rule.find_by!(key: "sample_rule")
    assert_equal true, rule.enabled
    assert_equal(-14, rule.trigger.with_indifferent_access.dig("offset", "days"))
    assert_equal "expires_on", rule.trigger.with_indifferent_access["anchor"]
  end

  test "sync_automation_rule can run without a save" do
    WidgetSetting.create!(enabled: false, advance_days: 3)

    setting = WidgetSetting.first
    setting.update_columns(enabled: true, advance_days: 21)
    WidgetSetting.sync_automation_rule

    rule = Automation::Rule.find_by!(key: "sample_rule")
    assert_equal true, rule.enabled
    assert_equal(-21, rule.trigger.with_indifferent_access.dig("offset", "days"))
  end
end

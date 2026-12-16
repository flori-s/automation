# frozen_string_literal: true

class WidgetSetting < ApplicationRecord
  include Automation::Ruleable

  automation_rule "sample_rule" do |record|
    {
      enabled: record.enabled,
      trigger: { "offset" => { "days" => -record.advance_days } }
    }
  end
end

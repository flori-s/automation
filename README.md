# Automation

Rails engine gem for **time-based automation rules** — JSON rules, relative-date triggers, a DB-backed job sweep (so you don’t need per-rule Delayed Job / Sidekiq scheduling), allow-listed host services, and an ops dashboard.

Requires **Ruby >= 3.0** and **Rails >= 6.1**.

## Install

```ruby
# Gemfile
gem "rails-automation"
```

```bash
bundle install
rails generate automation:install
rails automation:install:migrations
rails db:migrate
```

Mount (also added by the installer):

```ruby
# config/routes.rb
mount Automation::Engine => "/automation"
```

Opt a model in (`Automatable` schedules jobs on the record; `Ruleable` updates a rule when settings are saved):

```ruby
class Identification < ApplicationRecord
  include Automation::Automatable
end
```

Allow the host service a rule may call:

```ruby
# config/initializers/automation.rb
Rails.application.config.to_prepare do
  Automation::Actions::CallService.allow(
    "Identifications::ExpirationService",
    Identifications::ExpirationService
  )
end

Automation.configure do |config|
  # Optional multi-tenant (Apartment)
  # config.tenant_names = -> { CustomerTenant.all_tenants }
  # config.tenant_switch = ->(tenant, &block) { Apartment::Tenant.switch(tenant, &block) }
  # config.on_tenant_error = ->(error, tenant) { Rails.logger.error(error) }

  # Optional error reporter (Rollbar, Sentry, …)
  # config.on_error = ->(message, error) { Rollbar.error(message, error) }
end
```

Schedule one cron entry:

```cron
* * * * * cd /app && bin/rails automation:sweep
```

Sweep logs to `log/rails-automation_<RAILS_ENV>.log` (for example `log/rails-automation_development.log`) and to stdout.

## Rule JSON

```json
{
  "key": "identification_expiry",
  "name": "Identification expiry",
  "target_type": "Identification",
  "enabled": true,
  "trigger": {
    "type": "relative_date",
    "anchor": "expires_on",
    "offset": { "days": -30 },
    "conditions": { "active": true }
  },
  "action": {
    "type": "call_service",
    "params": { "service": "Identifications::ExpirationService" }
  },
  "cancel_conditions": { "active": false }
}
```

JSON is a one-time import (seed). After that, update the rule row directly — do not re-read the file.

```ruby
Automation::RuleImporter.new(JSON.parse(File.read("automations/identification_expiry.json"))).process

# later, when settings change:
Automation::RuleImporter.update("identification_expiry", enabled: true, trigger: { offset: { days: -14 } })
```

Settings models can own a rule, same pattern as `Automatable`:

```ruby
class IdentificationExpiryConfig < ApplicationRecord
  include Automation::Ruleable

  automation_rule "identification_expiry" do |record|
    {
      enabled: record.enabled?,
      trigger: { "offset" => { "days" => -record.advance_days } }
    }
  end
end
```

`after_commit` calls `RuleImporter.update`. Offset/action hashes are merged into the existing rule so the JSON preset (anchor, service, …) stays.

Enabling a rule (or changing its offset) does **not** walk the whole table in that request. It enqueues `Automation::SyncTargetsJob`, which schedules in batches and, for `relative_date`, only rows whose anchor date is today or later. Disabling still cancels pending jobs with one `UPDATE`. Tune with `config.sync_batch_size` (default 500) and `config.sync_queue` (default `"automation_sync"`).

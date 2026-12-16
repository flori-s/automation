# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.5]

### Changed

- Sweep logs go to `log/rails-automation_<RAILS_ENV>.log` (and stdout) instead of `log/development.log` / `log/production.log`
- Tenant switch failures are written to that log even when `on_tenant_error` is set

## [0.1.4]

### Added

- `Automation::Sweep.call` logs start, due job count, stale-claim releases, skipped claims, duration, and per-job outcomes (including cancel reasons)

## [0.1.3]

### Changed

- Enabling a rule no longer walks every target row inline. `RuleImporter.sync_targets` enqueues `Automation::SyncTargetsJob`, which schedules in batches (default 500) and only relative-date rows whose anchor is today or later. Disabling still cancels pending jobs with one `UPDATE`.

## [0.1.2]

### Added

- `Automation::RuleImporter.update(key, attributes)` updates an existing rule (JSON is import-only)
- `Automation::Ruleable` — `after_commit` on a settings model pushes `enabled` / offset / etc. onto the rule

## [0.1.1]

### Changed

- Published gem name is `rails-automation` (`automation` is already taken on RubyGems). The Ruby namespace stays `Automation`.

### Fixed

- Stop appending the gem `db/migrate` path so `rails automation:install:migrations` does not raise `DuplicateMigrationNameError`

## [0.1.0] - 2026-10-27

### Added

- Mountable Rails engine (`Automation::Engine`) with jobs and rules dashboard at `/automation`
- JSON rules with `relative_date` triggers and `call_service` actions
- `Automation::Automatable` for host models (schedule on create/update, cancel on destroy)
- DB-backed `automation_jobs` queue with `rake automation:sweep`
- Optional Apartment-style tenancy via `tenant_names` / `tenant_switch` / `on_tenant_error`
- Pluggable `on_error` reporter (defaults to `Rails.logger`)
- Rule import/export JSON and `rails generate automation:install`

# Upgrading Railsgauge

## Unreleased

- Cache metrics — automatic after upgrade. No dashboard changes required.
- Optional Rails cache option — `cache_group:` with `:fragment`, `:content`, `:provider`, `:analytics`, `:workflow` or `:state`. Other inputs map to `other`.
- Counts — one per operation. Multi-read results include `partial`. Fetch hits count once as reads.
- `completed` — no raised exception. Adapter-suppressed failures require backend telemetry.

Queue discovery is now automatic. Applications without a `queues` setting
collect all queues observed in backend job states and Active Job events,
instead of only `default`.

Remove `config.queues = ...` from `config/initializers/railsgauge.rb` to enable
discovery. Delete the initializer if it contains only that setting. Keep an
explicit list if you need to restrict collection or report zero gauges for
queues that have never had jobs. Assigning `nil` also restores discovery.

New queues appear on the next collection once they contain jobs. Observed
queues continue to report zero after draining until the collector restarts.
An empty backend still reports worker counts, but has no per-queue gauges.

## 0.1.0

Initial release.

### Migrating from per-app `Observability*` boilerplate

1. Replace `yabeda-rails`, `yabeda-prometheus`, and `yabeda-puma-plugin` in
   `Gemfile` with `gem "railsgauge"`.
2. Remove `config/observability.rb`, `config/puma-observability.rb`,
   `config/initializers/observability*.rb`, `lib/observability_*.rb`, and the
   manual `config/application.rb` `Observability` requires/middleware.
3. Queue names are discovered automatically. Only add
   `config/initializers/railsgauge.rb` to restrict the queues collected:

   ```ruby
   Railsgauge.configure do |config|
     config.queues = %w[default maintenance]
   end
   ```

4. In `config/puma.rb`, replace the `instance_eval` block with:

   ```ruby
   Railsgauge.configure_puma(self)
   ```

5. In `bin/jobs` (for dedicated job containers), replace the metrics server call
   with:

   ```ruby
   Railsgauge.start_job_server!
   ```

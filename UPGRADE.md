# Upgrading Railsgauge

## 0.1.0

Initial release.

### Migrating from per-app `Observability*` boilerplate

1. Replace `yabeda-rails`, `yabeda-prometheus`, and `yabeda-puma-plugin` in
   `Gemfile` with `gem "railsgauge"`.
2. Remove `config/observability.rb`, `config/puma-observability.rb`,
   `config/initializers/observability*.rb`, `lib/observability_*.rb`, and the
   manual `config/application.rb` `Observability` requires/middleware.
3. Add `config/initializers/railsgauge.rb` if your app uses custom queue names:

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

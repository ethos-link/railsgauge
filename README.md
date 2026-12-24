# Railsgauge

Low-boilerplate Prometheus metrics for Rails 8 applications running Puma behind
a reverse proxy (such as `kamal-proxy` or Thruster), with unified background job
telemetry for both **GoodJob** and **Solid Queue**.

## What it provides

- **Boot-order-safe multi-worker store**: initializes `Prometheus::Client`'s
  `DirectFileStore` before any metrics register — working identically whether
  booted via `bin/rails server` or `bundle exec puma`, with master-only temp
  directory cleanup on exit.
- **Bounded `yabeda-rails` labels**: keeps upstream `rails_*` controller metrics
  while bounding client-controlled `format` and `method` labels and normalizing
  `controller`.
- **Active Record diagnostics (`app_db_*`)**: uncached SQL query count and
  duration, connection pool capacity/busy/waiting/freshness (in both single and
  clustered Puma modes with a crash-resilient sampler), and unhandled
  `ActiveRecord::ConnectionTimeoutError` counts.
- **Unified background job telemetry (`app_jobs_*`)**: ActiveJob execution
  duration, queue wait latency, and completion counts, plus auto-detected queue
  depth and worker gauges for **GoodJob** and **Solid Queue** under one shared
  Prometheus schema.
- **One-line Puma & job listener setup**: `Railsgauge.configure_puma(self)` for
  web containers and `Railsgauge.start_job_server!` (1-thread `Puma::Server`,
  no WEBrick required) for dedicated job containers.
- **Zero overhead when disabled**: enabled automatically in `production` (or
  explicitly via configuration); does not load Yabeda in development or test.

## Installation

Add `railsgauge` to your application's `Gemfile`:

```ruby
gem "railsgauge"
```

## Usage

### 1. Queue discovery

No queue initializer is required. Railsgauge discovers queue names from GoodJob
or Solid Queue job states on every collection. Queues with ready, running,
failed, scheduled, blocked, or paused jobs appear automatically. Solid Queue
pause records also expose paused queues without jobs. After a queue drains,
its gauges report zero for the rest of the collector process's lifetime.
Queues without jobs have no gauges until observed; restarting the process
clears the observed queue names. Active Job execution metrics use the queue
name supplied by each job.

To restrict collection to specific queues, create
`config/initializers/railsgauge.rb`:

```ruby
# frozen_string_literal: true

Railsgauge.configure do |config|
  config.queues = %w[default maintenance insights]
end
```

`job_backend` is auto-detected (`:good_job` or `:solid_queue`), and DB-wide
queue depth gauges are collected on web processes (`ENV["SERVICE"] != "job"`) by
default so dedicated job containers do not duplicate database queries.

### 2. Wire Puma (`config/puma.rb`)

```ruby
Railsgauge.configure_puma(self)
```

In production, this binds the private `/metrics` endpoint to `0.0.0.0:9394`
(never exposed publicly unless you map the port). Outside production, it binds
to `127.0.0.1:9394` when explicitly enabled.

### 3. Dedicated job container (`bin/jobs`, optional)

```ruby
Railsgauge.start_job_server!
```

## Exported metrics

| Group | Metrics |
| --- | --- |
| `rails_*` | `requests_total`, `request_duration_seconds`, `view_runtime_seconds`, `db_runtime_seconds` (bounded `format`, `method`) |
| `puma_*` | `backlog`, `running`, `busy_threads`, `pool_capacity`, `max_threads`, `requests_count`, `workers`, `booted_workers`, `old_workers` |
| `app_db_*` | `queries_total`, `query_duration_seconds`, `pool_size`, `pool_busy`, `pool_waiting`, `pool_observed_at_seconds`, `connection_timeouts_total` |
| `app_cache_*` | `operations_total` (operation, group, result), `duration_seconds` (operation, group) |
| `app_jobs_*` | `execution_duration_seconds`, `queue_wait_seconds`, `executed_total`, `ready`, `oldest_ready_age_seconds`, `running`, `failed`, `scheduled`, `blocked` (Solid Queue), `paused`, `workers` |

Edge HTTP RED metrics (`requests`, `errors`, `duration`) are intentionally left
to your reverse proxy (`kamal-proxy`, nginx, Caddy, Envoy) instead of adding a
redundant Rack middleware.

## Configuration options

| Option | Default | Description |
| --- | --- | --- |
| `enabled` | `Rails.env.production?` | Boolean or callable enabling instrumentation |
| `port` | `9394` | TCP port for the private `/metrics` server |
| `bind` | `"0.0.0.0"` in production, `"127.0.0.1"` otherwise | Bind host for `/metrics` |
| `queues` | `nil` | Discover backend queues automatically; set an array to restrict `app_jobs_*` to those names |
| `job_backend` | `:auto` | `:auto`, `:good_job`, `:solid_queue`, or `:none` |
| `collect_queue_gauges` | `ENV["SERVICE"] != "job"` | Boolean or callable controlling DB-wide queue gauges |
| `pool_sample_interval` | `15` | Seconds between clustered worker DB pool samples |
| `allowed_formats` | `%w[html json xml text js turbo_stream */*]` | Bounded values for `rails_*` `format` label |
| `allowed_methods` | `%w[get head post put patch delete options trace connect]` | Bounded values for `rails_*` `method` label |

## Development

```sh
bundle install
bundle exec rake tools:install
bundle exec rake verify
```

Shared development tooling and release automation are provided by
[ethos-gemkit](https://github.com/ethos-link/ethos-gemkit).

## License

MIT. See [LICENSE.txt](LICENSE.txt).

## About Ethos Link

[Ethos Link](https://www.ethos-link.com) is a software company founded by
[Paulo Fidalgo](https://www.fidalgo.pt). This gem is part of the open-source
tooling we publish alongside our business products:

- [Reviato](https://www.reviato.com): collect private customer feedback and analyse public reviews.
- [Nuntio](https://www.nuntiohq.com): prepare, review and schedule social posts.
- [EthosPlaces](https://www.ethos.place): find places, opening hours and contact details.

Explore our [open-source projects](https://www.ethos-link.com/opensource).

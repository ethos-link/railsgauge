# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.3.0] - 2026-12-24


### Added

- record bounded Rails cache operations and latency




### Changed

- distinguish full and partial alias batches




### Fixed

- count distinct hits across cache key aliases



## [0.2.0] - 2026-12-05


### Added

- discover queues from backend job states



## [0.1.1] - 2026-12-05


### Fixed

- load Railtie unconditionally and detect job engines early



## [0.1.0] - 2026-12-05


### Added

- scaffold shared Rails 8 Prometheus observability gem



## [Unreleased]

### Added

- Initial Rails 8 observability gem with shared `DirectFileStore` setup, bounded
  `yabeda-rails` labels, Active Record SQL/pool/timeout collectors, unified
  ActiveJob/GoodJob/Solid Queue collectors, Puma configuration helper, and
  WEBrick-free job metrics listener.

# frozen_string_literal: true

require_relative "lib/railsgauge/version"

Gem::Specification.new do |spec|
  spec.name = "railsgauge"
  spec.version = Railsgauge::VERSION
  spec.authors = ["Paulo Fidalgo", "Ethos Link"]
  spec.email = ["devel@ethos-link.com"]

  spec.summary = "Low-boilerplate Prometheus metrics for Rails 8, Puma, Active Record, GoodJob, and Solid Queue"
  spec.description = "Opinionated Prometheus telemetry for Rails 8 applications running Puma behind a reverse proxy. Handles multi-worker DirectFileStore initialization before Rails boots, bounded yabeda-rails labels, Active Record SQL and connection pool metrics, unified ActiveJob/GoodJob/Solid Queue gauges, and a WEBrick-free Puma metrics listener for dedicated job processes."
  spec.homepage = "https://www.ethos-link.com/opensource/railsgauge"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 4.0"

  repo = "https://github.com/ethos-link/railsgauge"
  reference = "v#{spec.version}"

  spec.metadata = {
    "homepage_uri" => spec.homepage,
    "source_code_uri" => repo,
    "bug_tracker_uri" => "#{repo}/issues",
    "changelog_uri" => "#{repo}/blob/#{reference}/CHANGELOG.md",
    "documentation_uri" => spec.homepage,
    "funding_uri" => "https://www.reviato.com/",
    "github_repo" => "ssh://github.com/ethos-link/railsgauge",
    "allowed_push_host" => "https://rubygems.org",
    "rubygems_mfa_required" => "true"
  }

  spec.files = Dir.chdir(__dir__) do
    (Dir["lib/**/*", "test/**/*"] + ["CHANGELOG.md", "LICENSE.txt", "README.md", "UPGRADE.md"])
      .select { |file| File.file?(file) }
      .uniq
      .sort
  end
  spec.require_paths = ["lib"]

  spec.add_dependency "cgi"
  spec.add_dependency "puma", ">= 6.0"
  spec.add_dependency "railties", ">= 8.0", "< 9"
  spec.add_dependency "yabeda-prometheus", "~> 0.9"
  spec.add_dependency "yabeda-puma-plugin", "~> 0.9"
  spec.add_dependency "yabeda-rails", "~> 0.11"

  spec.add_development_dependency "minitest", "~> 5.0"
  spec.add_development_dependency "simplecov", "~> 0.22"
end

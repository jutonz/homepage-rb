source "https://rubygems.org"

ruby file: ".tool-versions"

gem "after_party"
gem "aws-sdk-s3"
gem "commonmarker", "~> 3.1"
gem "csv"
gem "faraday"
gem "image_hash"
gem "image_processing"
gem "importmap-rails"
gem "jbuilder"
gem "jwt"
gem "kaminari"
gem "money-rails", "~> 3.1"
gem "neighbor"
gem "opentelemetry-exporter-otlp", require: false
gem "opentelemetry-instrumentation-aws_sdk", require: false
gem "opentelemetry-instrumentation-faraday", require: false
gem "opentelemetry-instrumentation-net_http", require: false
gem "opentelemetry-instrumentation-pg", require: false
gem "opentelemetry-instrumentation-rails", require: false
gem "opentelemetry-sdk", require: false
gem "pg", "~> 1.7"
gem "prometheus_exporter", require: false
gem "puma", ">= 5.0"
gem "pundit"
gem "rails", "~> 8.1.4"
gem "ruby-vips"
gem "simple_form"
gem "solid_queue"
gem "sprockets-rails"
gem "stimulus-rails"
gem "tailwindcss-rails"
gem "turbo-rails"
gem "view_component"
gem "warden"

# Sentry
gem "stackprof"
gem "sentry-rails"

# Use Kredis to get higher-level data types in Redis [https://github.com/rails/kredis]
# gem "kredis"

# Use Active Model has_secure_password [https://guides.rubyonrails.org/active_model_basics.html#securepassword]
# gem "bcrypt", "~> 3.1.7"

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo-data", platforms: %i[windows jruby]

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false

group :development, :test do
  gem "archspec", require: false
  gem "brakeman", require: false
  gem "bullet"
  gem "debug", platforms: %i[mri windows]
  gem "factory_bot_rails"
  gem "mutineer", require: false
  gem "rspec-rails"
  gem "simplecov", require: false
  gem "simplecov_json_formatter", require: false
  gem "standard"
  gem "tapioca", "~> 0.20.0", require: false
end

group :development do
  gem "annotaterb"
  gem "ruby-lsp"
  gem "sorbet", "~> 0.6.13820"
  gem "web-console"

  # Add speed badges [https://github.com/MiniProfiler/rack-mini-profiler]
  # gem "rack-mini-profiler"
end

group :test do
  gem "capybara"
  gem "capybara-playwright-driver"
  gem "shoulda-matchers"
  gem "super_diff"
  gem "webmock"
end

gem "solid_cable", "~> 4.1"

gem "sorbet-runtime", "~> 0.6.13646"

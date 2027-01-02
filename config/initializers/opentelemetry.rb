if Rails.application.config.x.enable_metrics
  require "opentelemetry/sdk"
  require "opentelemetry-exporter-otlp"
  require(Rails.root.join("config/opentelemetry_instrumentations"))
  OpenTelemetryInstrumentations::REQUIRE_PATHS.each { |path| require(path) }

  ENV["OTEL_EXPORTER_OTLP_ENDPOINT"] = "http://otel-collector.monitoring.svc.cluster.local:4318"

  # https://opentelemetry.io/docs/languages/ruby/getting-started/
  OpenTelemetry::SDK.configure do |c|
    c.service_name = "homepage-rb"
    OpenTelemetryInstrumentations::NAMES.each { |name| c.use(name) }
  end
end

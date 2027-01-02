module OpenTelemetryInstrumentations
  REQUIRE_PATHS = %w[
    opentelemetry/instrumentation/rails
    opentelemetry/instrumentation/pg
    opentelemetry/instrumentation/faraday
    opentelemetry/instrumentation/net/http
    opentelemetry/instrumentation/aws_sdk
  ].freeze

  NAMES = %w[
    OpenTelemetry::Instrumentation::Rails
    OpenTelemetry::Instrumentation::PG
    OpenTelemetry::Instrumentation::Faraday
    OpenTelemetry::Instrumentation::Net::HTTP
    OpenTelemetry::Instrumentation::AwsSdk
  ].freeze

  def self.unregistered(names)
    registry = OpenTelemetry::Instrumentation.registry
    names.reject { |name| registry.lookup(name) }
  end
end

require("rails_helper")
require(Rails.root.join("config/opentelemetry_instrumentations"))
require("opentelemetry/sdk")
OpenTelemetryInstrumentations::REQUIRE_PATHS.each { |path| require(path) }

RSpec.describe OpenTelemetryInstrumentations do
  describe "NAMES" do
    it "lists exactly the instrumentations the app uses" do
      expect(described_class::NAMES).to contain_exactly(
        "OpenTelemetry::Instrumentation::Rails",
        "OpenTelemetry::Instrumentation::PG",
        "OpenTelemetry::Instrumentation::Faraday",
        "OpenTelemetry::Instrumentation::Net::HTTP",
        "OpenTelemetry::Instrumentation::AwsSdk"
      )
    end

    it "resolves every name to a registered instrumentation" do
      unregistered = described_class.unregistered(described_class::NAMES)

      expect(unregistered).to eq([])
    end
  end

  describe ".unregistered" do
    it "returns a name that matches no instrumentation" do
      names = ["OpenTelemetry::Instrumentation::Rials"]

      unregistered = described_class.unregistered(names)

      expect(unregistered).to eq(names)
    end
  end
end

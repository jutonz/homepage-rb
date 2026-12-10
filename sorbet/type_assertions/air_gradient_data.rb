# typed: strict
# frozen_string_literal: true

# The shim in sorbet/rbi/shims/air_gradient_data.rbi gives a static
# guarantee that rspec cannot see. `bin/srb tc` fails if that shim no
# longer narrows. This file must never load, so it lives under sorbet/.
module AirGradientDataTypeAssertions
  extend T::Sig

  sig do
    params(
      measures: AirGradient::Measures,
      sensor: AirGradient::Sensor
    ).void
  end
  def self.assertions(measures, sensor)
    T.assert_type!(measures.co2, T.nilable(Numeric))
    T.assert_type!(measures.humidity, T.nilable(Numeric))
    T.assert_type!(measures.nox, T.nilable(Numeric))
    T.assert_type!(measures.pm01, T.nilable(Numeric))
    T.assert_type!(measures.pm02, T.nilable(Numeric))
    T.assert_type!(measures.pm10, T.nilable(Numeric))
    T.assert_type!(measures.temp, Float)
    T.assert_type!(measures.tvoc, T.nilable(Numeric))

    T.assert_type!(sensor.name, String)
    T.assert_type!(sensor.url, String)
  end
end

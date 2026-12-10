# typed: strict

# Sorbet gives the readers of a `Data.define` no signature. See
# https://github.com/sorbet/sorbet/issues/7272 and ADR-0003. These
# declarations keep `MeasuresData` and `SensorData` a `Data` at runtime.
# A sensor can omit a field, so `from_json` stores nil for it.
module AirGradient
  class MeasuresData
    sig { returns(T.nilable(Numeric)) }
    def co2
    end

    sig { returns(T.nilable(Numeric)) }
    def humidity
    end

    sig { returns(T.nilable(Numeric)) }
    def nox
    end

    sig { returns(T.nilable(Numeric)) }
    def pm01
    end

    sig { returns(T.nilable(Numeric)) }
    def pm02
    end

    sig { returns(T.nilable(Numeric)) }
    def pm10
    end

    sig { returns(Float) }
    def temp
    end

    sig { returns(T.nilable(Numeric)) }
    def tvoc
    end
  end

  class SensorData
    sig { returns(String) }
    def name
    end

    sig { returns(String) }
    def url
    end
  end
end

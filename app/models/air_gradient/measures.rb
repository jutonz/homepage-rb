# typed: strict

module AirGradient
  MeasuresData = Data.define(
    :co2,
    :humidity,
    :nox,
    :pm01,
    :pm02,
    :pm10,
    :temp,
    :tvoc
  )

  class Measures < MeasuresData
    PATH = "/measures/current"

    sig { params(url: String).returns(Measures) }
    def self.current(url:)
      Client
        .new(url:)
        .get(PATH)
        .then { from_json(it.body) }
    end

    sig { params(json: T::Hash[String, T.untyped]).returns(Measures) }
    def self.from_json(json)
      new(
        co2: json["rco2"],
        humidity: json["rhumCompensated"],
        nox: json["noxIndex"],
        pm01: json["pm01"],
        pm02: json["pm02Compensated"],
        pm10: json["pm10"],
        temp: c_to_f(json["atmpCompensated"]),
        tvoc: json["tvocIndex"]
      )
    end

    sig { params(celsius: T.any(Integer, Float)).returns(Float) }
    def self.c_to_f(celsius)
      # Sorbet types Float#round as Integer or Float; with digits it is Float.
      T.cast(((celsius * 9.0 / 5) + 32).round(1), Float)
    end
  end
end

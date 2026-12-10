# typed: strict

module AirGradient
  SensorData = Data.define(:name, :url)

  class Sensor < SensorData
    sig { returns(Measures) }
    def current_measures = Measures.current(url:)
  end
end

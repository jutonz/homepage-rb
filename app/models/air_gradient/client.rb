# typed: strict

module AirGradient
  class Client
    sig { params(url: String).void }
    def initialize(url:)
      @conn = T.let(
        Faraday.new(url:) do |builder|
          builder.response(:json)
          builder.response(:raise_error)
        end,
        Faraday::Connection
      )
    end

    sig { params(path: String).returns(Faraday::Response) }
    def get(path)
      conn.get(path)
    end

    private

    sig { returns(Faraday::Connection) }
    attr_reader :conn
  end
end

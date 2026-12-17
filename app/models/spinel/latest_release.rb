# typed: strict

module Spinel
  class LatestRelease
    class UnexpectedResponse < StandardError; end

    URL = "https://api.github.com/repos/matz/spinel/releases/latest"

    sig { returns(ReleaseName) }
    def self.fetch = new.fetch

    sig { void }
    def initialize
      @connection = T.let(build_connection, Faraday::Connection)
    end

    sig { returns(ReleaseName) }
    def fetch
      response = @connection.get(URL)
      unless response.success?
        raise(UnexpectedResponse, "GitHub answered #{response.status}")
      end

      body = response.body
      unless body.is_a?(Hash)
        raise(UnexpectedResponse, "GitHub sent a body that is not an object")
      end

      ReleaseName.parse(body["tag_name"])
    end

    private

    sig { returns(Faraday::Connection) }
    def build_connection
      Faraday.new do |conn|
        conn.headers["Accept"] = "application/vnd.github+json"
        conn.response(:json)
        conn.response(:raise_error)
      end
    end
  end
end

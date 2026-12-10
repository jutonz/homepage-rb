module Parity
  module Host
    NO_ROUTE_URL = {
      "Darwin" => "http://0.0.0.1",
      "Linux" => "http://224.0.0.1"
    }

    def self.no_route_url(sysname)
      NO_ROUTE_URL.fetch(sysname)
    end
  end
end

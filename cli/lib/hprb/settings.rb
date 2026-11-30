module Hprb
  class Settings
    DEFAULT_URL = "https://app.jutonz.com"

    attr_reader :url, :api_token

    def self.resolve(env, file_data, url_flag = nil)
      url = present(url_flag) || present(env["HPRB_URL"]) ||
        present(file_data["url"]) || DEFAULT_URL
      token = present(env["HPRB_API_TOKEN"]) ||
        present(file_data["api_token"])
      new(url, token)
    end

    def self.present(value)
      return nil unless value.is_a?(String)
      value.empty? ? nil : value
    end

    def initialize(url, api_token)
      @url = url
      @api_token = api_token
    end
  end
end

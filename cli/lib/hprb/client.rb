require "json"
require "net/http"
require "openssl"
require "uri"

module Hprb
  class Client
    OPEN_TIMEOUT = 10
    READ_TIMEOUT = 30

    def self.parse_base(base_url)
      uri = URI.parse(base_url)
      web = uri.scheme == "http" || uri.scheme == "https"
      if !web || uri.host.to_s.empty?
        raise(UsageError.new("invalid URL: #{base_url}"))
      end
      uri
    rescue URI::InvalidURIError
      raise(UsageError.new("invalid URL: #{base_url}"))
    end

    def initialize(base_url, api_token)
      @base = Client.parse_base(base_url)
      @api_token = api_token
    end

    def get(path)
      request = Net::HTTP::Get.new(path)
      request["Authorization"] = "Bearer #{@api_token}"
      request["Accept"] = "application/json"
      interpret(perform(request))
    end

    def post(path, payload)
      body = JSON.generate(payload)
      request = Net::HTTP::Post.new(path)
      request["Authorization"] = "Bearer #{@api_token}"
      request["Accept"] = "application/json"
      request["Content-Type"] = "application/json"
      request.body = body
      interpret(perform(request))
    end

    def patch(path, payload)
      body = JSON.generate(payload)
      request = Net::HTTP::Patch.new(path)
      request["Authorization"] = "Bearer #{@api_token}"
      request["Accept"] = "application/json"
      request["Content-Type"] = "application/json"
      request.body = body
      interpret(perform(request))
    end

    def origin
      port = (@base.port == @base.default_port) ? "" : ":#{@base.port}"
      "#{@base.scheme}://#{@base.host}#{port}"
    end

    private

    def perform(request)
      http = Net::HTTP.new(@base.hostname, @base.port, nil)
      http.use_ssl = @base.scheme == "https"
      http.open_timeout = OPEN_TIMEOUT
      http.read_timeout = READ_TIMEOUT
      http.cert_store = trust_anchors if http.use_ssl?
      http.start { |conn| conn.request(request) }
    rescue Errno::ECONNREFUSED
      unreachable("connection refused")
    rescue SocketError
      unreachable("host not found")
    rescue Net::OpenTimeout, Net::ReadTimeout
      unreachable("timed out")
    rescue Errno::ECONNRESET, Errno::EPIPE, EOFError
      unreachable("connection lost")
    rescue Errno::EHOSTUNREACH, Errno::ENETUNREACH
      unreachable("no route to host")
    rescue OpenSSL::SSL::SSLError => error
      reason = if error.message.include?("certificate verify failed")
        "certificate verify failed"
      else
        "TLS handshake failed"
      end
      unreachable(reason)
    end

    # CRuby fills its default store when openssl loads, so a later write
    # to SSL_CERT_FILE only reaches a store that is built at connect time.
    def trust_anchors
      store = OpenSSL::X509::Store.new
      store.set_default_paths
      store
    end

    def unreachable(reason)
      raise(Error.new("cannot reach #{origin}: #{reason}"))
    end

    def interpret(response)
      code = response.code.to_i
      body = parse_json(response.body.to_s)
      return body if code >= 200 && code < 300 && body.is_a?(Hash)
      if code >= 200 && code < 300
        raise(Error.new("unexpected response from #{origin}"))
      end
      if body.is_a?(Hash) && body["error"].is_a?(String)
        raise(Error.new("#{body["error"]} (HTTP #{code})"))
      end
      messages = error_messages(body)
      raise(ValidationError.new(messages)) unless messages.empty?
      raise(Error.new("server returned HTTP #{code}"))
    end

    def error_messages(body)
      return [] unless body.is_a?(Hash)
      list = body["errors"]
      return [] unless list.is_a?(Array)
      return [] unless list.all? { |item| item.is_a?(String) }
      list
    end

    def parse_json(text)
      JSON.parse(text)
    rescue JSON::ParserError
      nil
    end
  end
end

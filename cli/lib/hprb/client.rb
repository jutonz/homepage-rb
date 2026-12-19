require "json"
require "net/http"
require "openssl"
require "uri"
require_relative "multipart_stream"

module Hprb
  class Client
    OPEN_TIMEOUT = 10
    READ_TIMEOUT = 30
    UPLOAD_READ_TIMEOUT = 300
    WRITE_TIMEOUT = 60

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
      interpret(perform(request, READ_TIMEOUT))
    end

    def post(path, payload)
      body = JSON.generate(payload)
      request = Net::HTTP::Post.new(path)
      request["Authorization"] = "Bearer #{@api_token}"
      request["Accept"] = "application/json"
      request["Content-Type"] = "application/json"
      request.body = body
      interpret(perform(request, READ_TIMEOUT))
    end

    def patch(path, payload)
      body = JSON.generate(payload)
      request = Net::HTTP::Patch.new(path)
      request["Authorization"] = "Bearer #{@api_token}"
      request["Accept"] = "application/json"
      request["Content-Type"] = "application/json"
      request.body = body
      interpret(perform(request, READ_TIMEOUT))
    end

    def delete(path)
      request = Net::HTTP::Delete.new(path)
      request["Authorization"] = "Bearer #{@api_token}"
      request["Accept"] = "application/json"
      interpret(perform(request, READ_TIMEOUT))
    end

    def post_file(path, file_path, progress)
      if File.directory?(file_path)
        raise(Error.new("cannot read #{file_path} (Errno::EISDIR)"))
      end
      file = begin
        File.open(file_path, "rb")
      rescue SystemCallError => error
        raise(Error.new("cannot read #{file_path} (#{error.class.name})"))
      end
      begin
        stream = MultipartStream.new(
          file, File.size(file_path), File.basename(file_path), progress
        )
        request = Net::HTTP::Post.new(path)
        request["Authorization"] = "Bearer #{@api_token}"
        request["Accept"] = "application/json"
        request["Content-Type"] = MultipartStream::CONTENT_TYPE
        request["Content-Length"] = stream.total.to_s
        request.body_stream = stream
        interpret(perform(request, UPLOAD_READ_TIMEOUT))
      ensure
        file.close
      end
    end

    def origin
      port = (@base.port == @base.default_port) ? "" : ":#{@base.port}"
      "#{@base.scheme}://#{@base.host}#{port}"
    end

    private

    def perform(request, read_timeout)
      connected = false
      http = Net::HTTP.new(@base.hostname, @base.port, nil)
      http.use_ssl = @base.scheme == "https"
      http.open_timeout = OPEN_TIMEOUT
      http.read_timeout = read_timeout
      http.write_timeout = WRITE_TIMEOUT
      http.cert_store = trust_anchors if http.use_ssl? # mutineer:disable-line condition_true -- Net::HTTP reads cert_store only for TLS
      http.start do |conn|
        connected = true
        conn.request(request)
      end
    rescue Errno::ECONNREFUSED
      unreachable("connection refused")
    rescue SocketError
      unreachable("host not found")
    rescue Net::OpenTimeout
      unreachable("timed out")
    rescue Net::ReadTimeout, Net::WriteTimeout
      interrupted("timed out")
    rescue Errno::ECONNRESET, Errno::EPIPE, EOFError
      interrupted("connection lost")
    rescue Errno::EHOSTUNREACH, Errno::ENETUNREACH
      unreachable("no route to host")
    rescue OpenSSL::SSL::SSLError => error
      interrupted("connection lost") if connected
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

    def interrupted(reason)
      raise(Interrupted.new("cannot reach #{origin}: #{reason}"))
    end

    def interpret(response)
      code = response.code.to_i
      body = parse_json(response.body.to_s)
      return body if code >= 200 && code < 300 && body.is_a?(Hash)
      if code >= 200 && code < 300
        raise(Error.new("unexpected response from #{origin}"))
      end
      if body.is_a?(Hash) && body["error"].is_a?(String)
        failed(code, "#{body["error"]} (HTTP #{code})")
      end
      messages = error_messages(body)
      raise(ValidationError.new(messages)) unless messages.empty?
      failed(code, "server returned HTTP #{code}")
    end

    def failed(code, message)
      raise(NotFound.new(message)) if code == 404
      raise(Error.new(message))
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
      nil # mutineer:disable-line boolean_literal -- read only via is_a?(Hash)
    end
  end
end

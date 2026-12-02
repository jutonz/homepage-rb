require "json"
require "openssl"
require "socket"

module Parity
  class StubServer
    USERS = {"good-token" => {"id" => 7, "email" => "user@example.com"}}
    GALLERIES = [
      {"id" => 7, "name" => "a"},
      {"id" => 1234, "name" => "b"},
      {"id" => 56, "name" => "Äpfel ✓"}
    ]
    GALLERY_REPLIES = {
      "good-token" => JSON.generate({"galleries" => GALLERIES}),
      "empty-list-token" => "{\"galleries\":[]}",
      "bad-shape-token" => "{\"items\":[]}",
      "extra-keys-token" => JSON.generate({
        "galleries" => [{"id" => 1, "name" => "a", "hidden" => false}],
        "page" => 1
      })
    }
    RECORDED_HEADERS = ["authorization", "accept", "cookie"]

    attr_reader :port, :requests

    def initialize(tls_context = nil, host: "127.0.0.1")
      @tcp = TCPServer.new(host, 0)
      @port = @tcp.addr[1]
      @requests = []
      @server = if tls_context
        OpenSSL::SSL::SSLServer.new(@tcp, tls_context)
      else
        @tcp
      end
    end

    def start
      @thread = Thread.new { loop { serve_one } }
      self
    end

    def stop
      @thread&.kill
      @tcp.close
    end

    private

    def serve_one
      socket = @server.accept
      handle(socket)
    rescue OpenSSL::SSL::SSLError, Errno::ECONNRESET, IOError
      nil
    ensure
      socket&.close
    end

    def handle(socket)
      request_line = socket.gets.to_s
      headers = {}
      while (line = socket.gets) && line != "\r\n"
        name, value = line.split(":", 2)
        headers[name.downcase] = value.to_s.strip
      end
      path = request_line.split[1]
      record(path, headers)
      token = headers["authorization"].to_s.delete_prefix("Bearer ")
      return reset(socket) if token == "reset-token"
      status, type, body = route(token, path)
      socket.write(
        "HTTP/1.1 #{status}\r\nContent-Type: #{type}\r\n" \
        "Content-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n" \
        "#{body}"
      )
    end

    def record(path, headers)
      @requests << {path:, headers: headers.slice(*RECORDED_HEADERS)}
    end

    def reset(socket)
      linger = [1, 0].pack("ii")
      socket.setsockopt(Socket::SOL_SOCKET, Socket::SO_LINGER, linger)
      socket.close
    end

    def route(token, path)
      if path == "/api/galleries" && GALLERY_REPLIES.key?(token)
        return ["200 OK", "application/json", GALLERY_REPLIES[token]]
      end
      case token
      when "boom-token" then ["500 Internal Server Error", "text/html", "<h1>"]
      when "html-token" then ["200 OK", "text/html", "<html></html>"]
      when "array-token" then ["200 OK", "application/json", "[1]"]
      when "number-token"
        ["422 Unprocessable Entity", "application/json", "{\"error\":5}"]
      when "redirect-token" then ["302 Found", "text/plain", "moved"]
      when "multiple-token"
        ["300 Multiple Choices", "application/json", "{}"]
      when "failed-array-token"
        ["422 Unprocessable Entity", "application/json", "[1]"]
      when "empty-token" then ["204 No Content", "text/plain", ""]
      else
        user = USERS[token]
        return ["200 OK", "application/json", JSON.generate(user)] if user
        error = JSON.generate({"error" => "Token is missing or invalid"})
        ["401 Unauthorized", "application/json", error]
      end
    end
  end
end

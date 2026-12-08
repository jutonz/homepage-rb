require "timeout"
require_relative "../support/harness"

RSpec.describe Hprb::Client do
  def get_message(url, token = "good-token")
    described_class.new(url, token).get("/api/current_user")
  rescue Hprb::Error => error
    error.message
  end

  def with_env_all(names, value, &block)
    names.reverse.reduce(block) do |inner, name|
      -> { Harness.with_env(name, value, &inner) }
    end.call
  end

  describe "#get" do
    it "returns the parsed body and sends the token and Accept header" do
      Harness.with_server do |server|
        user = described_class.new(Harness.url_of(server), "good-token")
          .get("/api/current_user")

        expect([user, server.requests]).to eq([
          {"id" => 7, "email" => "user@example.com"},
          [{verb: "GET", path: "/api/current_user",
            headers: {"authorization" => "Bearer good-token",
                      "accept" => "application/json"},
            body: ""}]
        ])
      end
    end

    it "maps a rejected token to the server error and the code" do
      Harness.with_server do |server|
        message = get_message(Harness.url_of(server), "bad")

        expect([message, server.requests.size]).to eq(
          ["Token is missing or invalid (HTTP 401)", 1]
        )
      end
    end

    it "maps a non-2xx reply without a JSON error to the code" do
      Harness.with_server do |server|
        message = get_message(Harness.url_of(server), "boom-token")

        expect([message, server.requests.size]).to eq(
          ["server returned HTTP 500", 1]
        )
      end
    end

    it "maps a redirect to the code and does not follow it" do
      Harness.with_server do |server|
        message = get_message(Harness.url_of(server), "redirect-token")

        expect([message, server.requests.size]).to eq(
          ["server returned HTTP 302", 1]
        )
      end
    end

    it "maps a JSON error that is not a string to the code" do
      Harness.with_server do |server|
        message = get_message(Harness.url_of(server), "number-token")

        expect([message, server.requests.size]).to eq(
          ["server returned HTTP 422", 1]
        )
      end
    end

    it "maps a 2xx reply that is not JSON to an unexpected response" do
      Harness.with_server do |server|
        message = get_message(Harness.url_of(server), "html-token")

        expect(message).to eq(
          "unexpected response from #{Harness.url_of(server)}"
        )
      end
    end

    it "maps a 2xx JSON reply that is not an object likewise" do
      Harness.with_server do |server|
        message = get_message(Harness.url_of(server), "array-token")

        expect(message).to eq(
          "unexpected response from #{Harness.url_of(server)}"
        )
      end
    end
  end

  describe "#get reply shapes" do
    it "maps a 300 reply with an object body to the code" do
      Harness.with_server do |server|
        message = get_message(Harness.url_of(server), "multiple-token")

        expect([message, server.requests.size]).to eq(
          ["server returned HTTP 300", 1]
        )
      end
    end

    it "maps a failed reply with a JSON array body to the code" do
      Harness.with_server do |server|
        message = get_message(Harness.url_of(server), "failed-array-token")

        expect([message, server.requests.size]).to eq(
          ["server returned HTTP 422", 1]
        )
      end
    end

    it "maps a 2xx reply with no body to an unexpected response" do
      Harness.with_server do |server|
        message = get_message(Harness.url_of(server), "empty-token")

        expect(message).to eq(
          "unexpected response from #{Harness.url_of(server)}"
        )
      end
    end

    it "reaches an IPv6 literal host" do
      Harness.with_server(host: "::1") do |server|
        user = described_class.new("http://[::1]:#{server.port}", "good-token")
          .get("/api/current_user")

        expect([user["email"], server.requests.size]).to eq(
          ["user@example.com", 1]
        )
      end
    end

    it "ignores proxy variables" do
      Harness.with_server do |proxy|
        host = "http://hprb-proxy-check.invalid"
        variables = ["http_proxy", "HTTP_PROXY"]

        message = Harness.allowing_host("hprb-proxy-check.invalid") do
          with_env_all(variables, Harness.url_of(proxy)) { get_message(host) }
        end

        expect([message, proxy.requests]).to eq(
          ["cannot reach #{host}: host not found", []]
        )
      end
    end
  end

  describe "#post" do
    def post_message(url, token = "good-token")
      described_class.new(url, token)
        .post("/api/issues", {"project" => "INFRA", "title" => "T"})
    rescue Hprb::Error => error
      error
    end

    def with_reply(status, body, &block)
      Harness.with_reply(status, body, &block)
    end

    def shape_error(body)
      with_reply("422 Unprocessable Content", body) do |url|
        error = post_message(url)
        [error.class, error.message]
      end
    end

    it "sends the JSON payload with its headers and returns the reply" do
      Harness.with_server do |server|
        reply = post_message(Harness.url_of(server))

        body = "{\"project\":\"INFRA\",\"title\":\"T\"}"
        record = server.requests.first
        expect([reply["issue"]["identifier"], server.requests.size]).to eq(
          ["INFRA-42", 1]
        )
        expect(record.except(:headers)).to eq(
          {verb: "POST", path: "/api/issues", body:}
        )
        expect(record[:headers].except("content-length")).to eq(
          {"authorization" => "Bearer good-token",
           "accept" => "application/json",
           "content-type" => "application/json"}
        )
      end
    end

    it "answers a POST to another path as the stub does for a GET" do
      Harness.with_server do |server|
        reply = described_class.new(Harness.url_of(server), "good-token")
          .post("/api/other", {"a" => 1})

        expect(reply.key?("issue")).to be(false)
        expect(server.requests.map { |request| request[:path] }).to eq(
          ["/api/other"]
        )
      end
    end

    it "sends the raw UTF-8 bytes of a non-ASCII body" do
      Harness.with_server do |server|
        described_class.new(Harness.url_of(server), "good-token")
          .post("/api/issues", {"project" => "INFRA", "title" => "Ä✓"})

        json = "{\"project\":\"INFRA\",\"title\":\"Ä✓\"}"
        expect(server.requests.first[:body].b).to eq(json.b)
      end
    end

    it "raises a ValidationError for a list of error strings" do
      body = "{\"errors\":[\"A is bad\",\"B is bad\"]}"
      with_reply("422 Unprocessable Content", body) do |url|
        error = post_message(url)

        expect([error.class, error.messages, error.message, error.status])
          .to eq([Hprb::ValidationError, ["A is bad", "B is bad"],
            "A is bad\nB is bad", 1])
      end
    end

    {
      "an empty list" => "{\"errors\":[]}",
      "a list of numbers" => "{\"errors\":[1]}",
      "a mixed list" => "{\"errors\":[\"a\",2]}",
      "a string" => "{\"errors\":\"a\"}",
      "an object" => "{\"errors\":{\"a\":\"b\"}}",
      "no error key" => "{}",
      "an array body" => "[1]"
    }.each do |name, body|
      it "keeps the code message when errors is #{name}" do
        expect(shape_error(body)).to eq(
          [Hprb::Error, "server returned HTTP 422"]
        )
      end
    end

    it "prefers a String error over errors" do
      body = "{\"error\":\"Nope\",\"errors\":[\"A is bad\"]}"
      with_reply("422 Unprocessable Content", body) do |url|
        error = post_message(url)

        expect([error.class, error.message]).to eq(
          [Hprb::Error, "Nope (HTTP 422)"]
        )
      end
    end

    it "does not treat errors in a 2xx reply as a failure" do
      body = "{\"errors\":[\"A\"]}"
      with_reply("201 Created", body) do |url|
        reply = post_message(url)

        expect(reply).to eq({"errors" => ["A"]})
      end
    end
  end

  describe "#patch" do
    def patch_message(url, token = "good-token")
      described_class.new(url, token)
        .patch("/api/issues/INFRA-1", {"title" => "T"})
    rescue Hprb::Error => error
      error
    end

    it "sends the JSON payload with its headers and returns the reply" do
      Harness.with_server do |server|
        reply = patch_message(Harness.url_of(server))

        record = server.requests.first
        expect([reply["issue"]["title"], server.requests.size]).to eq(
          ["T", 1]
        )
        expect(record.except(:headers)).to eq({
          verb: "PATCH", path: "/api/issues/INFRA-1",
          body: "{\"title\":\"T\"}"
        })
        expect(record[:headers].except("content-length")).to eq(
          {"authorization" => "Bearer good-token",
           "accept" => "application/json",
           "content-type" => "application/json"}
        )
        expect(record[:headers]["content-length"]).to eq("13")
      end
    end

    it "sends the raw UTF-8 bytes of a non-ASCII body" do
      Harness.with_server do |server|
        described_class.new(Harness.url_of(server), "good-token")
          .patch("/api/issues/INFRA-1", {"title" => "Ä✓"})

        json = "{\"title\":\"Ä✓\"}"
        expect(server.requests.first[:body].b).to eq(json.b)
        expect(server.requests.first[:headers]["content-length"])
          .to eq(json.bytesize.to_s)
      end
    end

    it "raises a ValidationError for a list of error strings" do
      Harness.with_reply(
        "422 Unprocessable Content", "{\"errors\":[\"A is bad\"]}"
      ) do |url|
        error = patch_message(url)

        expect([error.class, error.messages, error.status])
          .to eq([Hprb::ValidationError, ["A is bad"], 1])
      end
    end

    it "raises the server's message for a 404" do
      Harness.with_server do |server|
        client = described_class.new(Harness.url_of(server), "good-token")

        expect { client.patch("/api/issues/NOPE-9", {"title" => "T"}) }
          .to raise_error(Hprb::Error, "Issue not found (HTTP 404)")
      end
    end
  end

  describe "network failures" do
    it "maps a refused connection" do
      url = "http://127.0.0.1:#{Harness.closed_port}"

      expect(get_message(url)).to eq(
        "cannot reach #{url}: connection refused"
      )
    end

    it "maps a read timeout" do
      stub_const("Hprb::Client::READ_TIMEOUT", 0.2)
      silent = ->(_socket) { sleep(5) }
      Harness.with_raw_server(silent) do |port|
        url = "http://127.0.0.1:#{port}"

        expect(get_message(url)).to eq("cannot reach #{url}: timed out")
      end
    end

    it "maps a connection closed before any reply" do
      hang_up = lambda do |socket|
        while (line = socket.gets) && line != "\r\n"; end
        socket.close
      end
      Harness.with_raw_server(hang_up) do |port|
        url = "http://127.0.0.1:#{port}"

        expect(get_message(url)).to eq(
          "cannot reach #{url}: connection lost"
        )
      end
    end

    it "maps a connection reset by the server" do
      Harness.with_server do |server|
        url = Harness.url_of(server)

        message = get_message(url, "reset-token")

        expect([message, server.requests.empty?]).to eq(
          ["cannot reach #{url}: connection lost", false]
        )
      end
    end

    it "maps a host with no route and a network that is unreachable" do
      messages = [Errno::EHOSTUNREACH, Errno::ENETUNREACH].map do |error|
        allow_any_instance_of(Net::HTTP).to receive(:start).and_raise(error)
        get_message("http://192.0.2.7:8080")
      end

      expect(messages).to eq(
        ["cannot reach http://192.0.2.7:8080: no route to host"] * 2
      )
    end

    it "maps an open timeout" do
      skip("this host does not black-hole #{Harness::BLACK_HOLE}") unless
        Harness.black_hole?
      stub_const("Hprb::Client::OPEN_TIMEOUT", 0.2)
      url = "http://#{Harness::BLACK_HOLE}:81"

      message = Harness.allowing_host(Harness::BLACK_HOLE) do
        Timeout.timeout(5) { get_message(url) }
      end

      expect(message).to eq("cannot reach #{url}: timed out")
    end

    it "maps a server that does not speak TLS" do
      handler = ->(socket) { socket.write("HTTP/1.1 400 Bad\r\n\r\n") }
      Harness.with_raw_server(handler) do |port|
        url = "https://127.0.0.1:#{port}"

        expect(get_message(url)).to eq(
          "cannot reach #{url}: TLS handshake failed"
        )
      end
    end

    it "trusts the CA that SSL_CERT_FILE names at connect time" do
      Harness.with_tls_server do |server, ca|
        url = "https://127.0.0.1:#{server.port}"
        untrusted = get_message(url)

        trusted = Harness.with_env("SSL_CERT_FILE", ca) do
          described_class.new(url, "good-token").get("/api/current_user")
        end

        expect([untrusted, trusted["email"], server.requests.size]).to eq(
          ["cannot reach #{url}: certificate verify failed",
            "user@example.com", 1]
        )
      end
    end
  end

  describe ".new" do
    it "rejects each URL that is not http(s) with a host" do
      messages = ["nope", "ftp://example.com", "http://", "http://a b"]
        .map do |url|
          described_class.new(url, "t")
        rescue Hprb::UsageError => error
          [error.status, error.message]
        end

      expect(messages).to eq([
        [2, "invalid URL: nope"],
        [2, "invalid URL: ftp://example.com"],
        [2, "invalid URL: http://"],
        [2, "invalid URL: http://a b"]
      ])
    end
  end
end

require_relative "../support/harness"

RSpec.describe Hprb::CLI, "login" do
  def login(server, home, args: [], env: {}, stdin: "good-token\n")
    Harness.run(
      ["login", "--url", Harness.url_of(server), *args],
      env: {"HOME" => home}.merge(env), stdin:
    )
  end

  def run_with_cert_file(bundle, url, home)
    Harness.with_env("SSL_CERT_FILE", bundle) do
      env = {"HOME" => home, "SSL_CERT_FILE" => bundle}
      Harness.run(["login", "--url", url], env:, stdin: "good-token\n")
    end
  end

  it "saves the url and token with mode 0600 and reports the user" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        outcome = login(server, home)

        url = Harness.url_of(server)
        expect([outcome.to_a, File.read(path), Harness.mode_of(path)]).to eq([
          [0, "Logged in to #{url} as user@example.com\n", ""],
          "{\"url\":\"#{url}\",\"api_token\":\"good-token\"}\n",
          0o600
        ])
      end
    end
  end

  it "creates the config directories with mode 0700" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        login(server, home)

        dirs = [".config", ".config/hprb"].map do |dir|
          Harness.mode_of(File.join(home, dir))
        end
        expect([dirs, File.file?(path)]).to eq([[0o700, 0o700], true])
      end
    end
  end

  it "replaces an earlier file and sets mode 0600" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        Harness.seed(path, "{\"url\":\"x\",\"api_token\":\"old\"}", 0o644)

        outcome = login(server, home)

        expect([outcome.status, File.read(path), Harness.mode_of(path)]).to eq(
          [0, "{\"url\":\"#{Harness.url_of(server)}\"," \
            "\"api_token\":\"good-token\"}\n", 0o600]
        )
      end
    end
  end

  it "writes the file under an absolute XDG_CONFIG_HOME" do
    Harness.with_home do |home, default_path|
      Harness.with_server do |server|
        xdg = File.join(home, "xdg")

        outcome = login(server, home, env: {"XDG_CONFIG_HOME" => xdg})

        expect([
          outcome.status,
          File.file?(File.join(xdg, "hprb", "config.json")),
          File.exist?(default_path)
        ]).to eq([0, true, false])
      end
    end
  end

  it "ignores an empty XDG_CONFIG_HOME" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        status = Dir.chdir(home) do
          login(server, home, env: {"XDG_CONFIG_HOME" => ""}).status
        end

        expect([status, File.file?(path)]).to eq([0, true])
      end
    end
  end

  it "ignores a relative XDG_CONFIG_HOME" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        status = Dir.chdir(home) do
          login(server, home, env: {"XDG_CONFIG_HOME" => "rel"}).status
        end

        expect([status, File.file?(path)]).to eq([0, true])
      end
    end
  end

  it "names the resolved XDG path when it cannot write there" do
    Harness.with_home do |home, _path|
      Harness.with_server do |server|
        blocker = File.join(home, "blocker")
        File.write(blocker, "")

        outcome = login(server, home, env: {"XDG_CONFIG_HOME" => blocker})

        expect(outcome.to_a).to eq([
          1, "", "hprb: cannot write #{blocker}/hprb/config.json " \
            "(Errno::EEXIST)\n"
        ])
      end
    end
  end

  it "prints the user as JSON in either position and not the token" do
    Harness.with_home do |home, _path|
      Harness.with_server do |server|
        url = Harness.url_of(server)
        before = Harness.run(
          ["--json", "login", "--url", url],
          env: {"HOME" => home}, stdin: "good-token\n"
        )
        after = login(server, home, args: ["--json"])

        expected = "{\"url\":\"#{url}\"," \
          "\"user\":{\"id\":7,\"email\":\"user@example.com\"}}\n"
        expect([before.to_a, after.to_a]).to eq(
          [[0, expected, ""], [0, expected, ""]]
        )
      end
    end
  end

  it "sends the token with white space removed" do
    Harness.with_home do |home, _path|
      Harness.with_server do |server|
        outcome = login(server, home, stdin: "  good-token \t\r\nignored\n")

        expect([outcome.status, server.requests.map { |r| r[:headers] }])
          .to eq([0, [{"authorization" => "Bearer good-token",
                       "accept" => "application/json"}]])
      end
    end
  end

  it "stops with no request when the token line is empty or missing" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        outcomes = ["", "\n", "   \n"].map { |s| login(server, home, stdin: s) }

        expect([outcomes.map(&:to_a), server.requests, File.exist?(path)])
          .to eq([[[1, "", "hprb: no API token given\n"]] * 3, [], false])
      end
    end
  end

  it "exits 1 on a rejected token and leaves no file" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        outcome = login(server, home, stdin: "bad\n")

        expect([outcome.to_a, File.exist?(path), server.requests.size]).to eq([
          [1, "", "hprb: Token is missing or invalid (HTTP 401)\n"], false, 1
        ])
      end
    end
  end

  it "keeps an earlier file's text and mode on a rejected token" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        Harness.seed(path, "{\"url\":\"x\",\"api_token\":\"old\"}\n", 0o640)

        outcome = login(server, home, stdin: "bad\n")

        expect([outcome.status, File.read(path), Harness.mode_of(path)]).to eq(
          [1, "{\"url\":\"x\",\"api_token\":\"old\"}\n", 0o640]
        )
      end
    end
  end

  it "writes no file when the server cannot be reached" do
    Harness.with_home do |home, path|
      url = "http://127.0.0.1:#{Harness.closed_port}"

      outcome = Harness.run(
        ["login", "--url", url],
        env: {"HOME" => home}, stdin: "good-token\n"
      )

      expect([outcome.to_a, File.exist?(path)]).to eq([
        [1, "", "hprb: cannot reach #{url}: connection refused\n"], false
      ])
    end
  end

  it "writes no file when the reply is not a JSON object" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        outcome = login(server, home, stdin: "html-token\n")

        expect([outcome.to_a, File.exist?(path)]).to eq([
          [1, "", "hprb: unexpected response from " \
            "#{Harness.url_of(server)}\n"], false
        ])
      end
    end
  end

  it "uses the url flag over HPRB_URL and saves it" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        dead = "http://127.0.0.1:#{Harness.closed_port}"

        outcome = login(server, home, env: {"HPRB_URL" => dead})

        expect([outcome.status, JSON.parse(File.read(path))["url"]]).to eq(
          [0, Harness.url_of(server)]
        )
      end
    end
  end

  it "uses HPRB_URL over the file url" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        Harness.seed(path, "{\"url\":\"http://127.0.0.1:1\"}\n", 0o600)
        env = {"HOME" => home, "HPRB_URL" => Harness.url_of(server)}

        outcome = Harness.run(["login"], env:, stdin: "good-token\n")

        expect([outcome.status, JSON.parse(File.read(path))["url"]]).to eq(
          [0, Harness.url_of(server)]
        )
      end
    end
  end

  it "uses the file url when no flag or variable is set" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        Harness.seed(path, "{\"url\":\"#{Harness.url_of(server)}\"}\n", 0o600)

        outcome = Harness.run(
          ["login"], env: {"HOME" => home}, stdin: "good-token\n"
        )

        expect([outcome.status, server.requests.size]).to eq([0, 1])
      end
    end
  end

  it "treats an empty url flag and HPRB_URL as unset" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        Harness.seed(path, "{\"url\":\"#{Harness.url_of(server)}\"}\n", 0o600)
        env = {"HOME" => home, "HPRB_URL" => ""}

        outcome = Harness.run(
          ["login", "--url", ""], env:, stdin: "good-token\n"
        )

        expect([outcome.status, server.requests.size]).to eq([0, 1])
      end
    end
  end

  it "reports a config file that is not JSON and sends nothing" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        Harness.seed(path, "{nope", 0o600)

        outcome = login(server, home)

        expect([outcome.to_a, server.requests]).to eq(
          [[1, "", "hprb: #{path} is not valid JSON\n"], []]
        )
      end
    end
  end

  it "does not read HPRB_API_TOKEN" do
    Harness.with_home do |home, _path|
      Harness.with_server do |server|
        env = {"HPRB_API_TOKEN" => "good-token"}

        outcome = login(server, home, env:, stdin: "")

        expect([outcome.to_a, server.requests]).to eq(
          [[1, "", "hprb: no API token given\n"], []]
        )
      end
    end
  end

  it "uses the SSL_CERT_FILE that the user sets and not a fallback" do
    Harness.with_home do |home, _path|
      Harness.with_tls_server do |server, ca|
        url = "https://127.0.0.1:#{server.port}"

        trusted = run_with_cert_file(ca, url, home)
        untrusted = run_with_cert_file("/nonexistent.pem", url, home)

        expect([trusted.status, untrusted.to_a]).to eq([
          0, [1, "", "hprb: cannot reach #{url}: certificate verify failed\n"]
        ])
      end
    end
  end
end

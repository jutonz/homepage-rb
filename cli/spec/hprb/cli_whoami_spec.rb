require_relative "../support/harness"

RSpec.describe Hprb::CLI, "whoami" do
  it "prints the user for the saved token" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        url = Harness.url_of(server)
        Harness.seed_config(path, url, "good-token")

        outcome = Harness.run(["whoami"], env: {"HOME" => home})

        expect([outcome.to_a, server.requests.map { |r| r[:path] }]).to eq([
          [0, "Logged in to #{url} as user@example.com\n", ""],
          ["/api/current_user"]
        ])
      end
    end
  end

  it "prints JSON in either position" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        url = Harness.url_of(server)
        Harness.seed_config(path, url, "good-token")
        env = {"HOME" => home}

        before = Harness.run(["--json", "whoami"], env:)
        after = Harness.run(["whoami", "--json"], env:)

        expected = "{\"url\":\"#{url}\"," \
          "\"user\":{\"id\":7,\"email\":\"user@example.com\"}}\n"
        expect([before.to_a, after.to_a]).to eq(
          [[0, expected, ""], [0, expected, ""]]
        )
      end
    end
  end

  it "prefers HPRB_API_TOKEN over the saved token" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        Harness.seed_config(path, Harness.url_of(server), "bad")
        env = {"HOME" => home, "HPRB_API_TOKEN" => "good-token"}

        outcome = Harness.run(["whoami"], env:)

        expect([outcome.status, server.requests.map { |r| r[:headers] }])
          .to eq([0, [{"authorization" => "Bearer good-token",
                       "accept" => "application/json"}]])
      end
    end
  end

  it "falls back to the saved token when HPRB_API_TOKEN is empty" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        Harness.seed_config(path, Harness.url_of(server), "good-token")
        env = {"HOME" => home, "HPRB_API_TOKEN" => ""}

        outcome = Harness.run(["whoami"], env:)

        expect([outcome.status, server.requests.size]).to eq([0, 1])
      end
    end
  end

  it "prefers HPRB_URL over the saved url" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        Harness.seed_config(path, "http://127.0.0.1:1", "good-token")
        env = {"HOME" => home, "HPRB_URL" => Harness.url_of(server)}

        outcome = Harness.run(["whoami", "--json"], env:)

        expect([outcome.status, server.requests.size]).to eq([0, 1])
      end
    end
  end

  it "reads the file under an absolute XDG_CONFIG_HOME" do
    Harness.with_home do |home, _path|
      Harness.with_server do |server|
        xdg = File.join(home, "xdg")
        Harness.seed_config(File.join(xdg, "hprb", "config.json"),
          Harness.url_of(server), "good-token")
        env = {"HOME" => home, "XDG_CONFIG_HOME" => xdg}

        outcome = Harness.run(["whoami"], env:)

        expect([outcome.status, server.requests.size]).to eq([0, 1])
      end
    end
  end

  it "reads HOME's file when XDG_CONFIG_HOME is empty" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        Harness.seed_config(path, Harness.url_of(server), "good-token")
        env = {"HOME" => home, "XDG_CONFIG_HOME" => ""}

        status = Dir.chdir(home) { Harness.run(["whoami"], env:).status }

        expect([status, server.requests.size]).to eq([0, 1])
      end
    end
  end

  it "reads HOME's file when XDG_CONFIG_HOME is relative" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        Harness.seed_config(path, Harness.url_of(server), "good-token")
        env = {"HOME" => home, "XDG_CONFIG_HOME" => "rel"}

        status = Dir.chdir(home) { Harness.run(["whoami"], env:).status }

        expect([status, server.requests.size]).to eq([0, 1])
      end
    end
  end

  it "asks for a login and sends nothing when there is no token" do
    Harness.with_home do |home, _path|
      Harness.with_server do |server|
        env = {"HOME" => home, "HPRB_URL" => Harness.url_of(server)}

        outcome = Harness.run(["whoami"], env:)

        expect([outcome.to_a, server.requests]).to eq(
          [[1, "", "hprb: not logged in; run hprb login\n"], []]
        )
      end
    end
  end

  it "reports a rejected token" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        Harness.seed_config(path, Harness.url_of(server), "bad")

        outcome = Harness.run(["whoami"], env: {"HOME" => home})

        expect([outcome.to_a, server.requests.size]).to eq(
          [[1, "", "hprb: Token is missing or invalid (HTTP 401)\n"], 1]
        )
      end
    end
  end

  it "reports a config file that is not JSON" do
    Harness.with_home do |home, path|
      Harness.seed(path, "{nope", 0o600)

      outcome = Harness.run(["whoami"], env: {"HOME" => home})

      expect(outcome.to_a).to eq([1, "", "hprb: #{path} is not valid JSON\n"])
    end
  end

  it "reports a config file that is not a JSON object" do
    Harness.with_home do |home, path|
      Harness.seed(path, "[1]", 0o600)

      outcome = Harness.run(["whoami"], env: {"HOME" => home})

      expect(outcome.to_a).to eq(
        [1, "", "hprb: #{path} is not a JSON object\n"]
      )
    end
  end

  it "reports a config file that it cannot read and sends nothing" do
    skip("root reads any file") if Process.euid.zero?
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        Harness.seed_config(path, Harness.url_of(server), "good-token")
        File.chmod(0o000, path)

        outcome = Harness.run(["whoami"], env: {"HOME" => home})

        expect([outcome.to_a, server.requests]).to eq([
          [1, "", "hprb: cannot read #{path} (Errno::EACCES)\n"], []
        ])
      end
    end
  end

  it "stops with no file read when HOME is unset or empty" do
    Harness.with_server do |server|
      outcomes = [{}, {"HOME" => ""}, {"HOME" => "", "XDG_CONFIG_HOME" => "x"}]
        .map { |env| Harness.run(["whoami"], env:).to_a }

      expect([outcomes, server.requests]).to eq(
        [[[1, "", "hprb: HOME is not set\n"]] * 3, []]
      )
    end
  end

  it "reads an absolute XDG_CONFIG_HOME when HOME is unset" do
    Harness.with_home do |home, _path|
      Harness.with_server do |server|
        xdg = File.join(home, "xdg")
        Harness.seed_config(File.join(xdg, "hprb", "config.json"),
          Harness.url_of(server), "good-token")

        outcome = Harness.run(["whoami"], env: {"XDG_CONFIG_HOME" => xdg})

        expect([outcome.status, server.requests.size]).to eq([0, 1])
      end
    end
  end

  it "does not write the config file" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        Harness.seed_config(path, Harness.url_of(server), "good-token")
        before = File.read(path)

        outcome = Harness.run(["whoami"], env: {"HOME" => home})

        expect([outcome.status, File.read(path)]).to eq([0, before])
      end
    end
  end
end

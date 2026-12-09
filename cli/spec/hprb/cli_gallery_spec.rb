require_relative "../support/harness"

RSpec.describe Hprb::CLI, "gallery" do
  it "prints one aligned line per gallery" do
    Harness.with_server do |server|
      env = {"HOME" => "/nonexistent",
             "HPRB_URL" => Harness.url_of(server),
             "HPRB_API_TOKEN" => "good-token"}

      outcome = Harness.run(["gallery", "list"], env:)

      expect([outcome.to_a, server.requests]).to eq([
        [0, "   7  a\n1234  b\n  56  Äpfel ✓\n", ""],
        [{verb: "GET", path: "/api/galleries",
          headers: {"authorization" => "Bearer good-token",
                    "accept" => "application/json"},
          body: ""}]
      ])
    end
  end

  it "prints No galleries. for an empty list" do
    Harness.with_server do |server|
      env = {"HOME" => "/nonexistent",
             "HPRB_URL" => Harness.url_of(server),
             "HPRB_API_TOKEN" => "empty-list-token"}

      outcome = Harness.run(["gallery", "list"], env:)

      expect([outcome.to_a, server.requests.size]).to eq(
        [[0, "No galleries.\n", ""], 1]
      )
    end
  end

  it "prints JSON when --json comes before the command" do
    Harness.with_server do |server|
      env = {"HOME" => "/nonexistent",
             "HPRB_URL" => Harness.url_of(server),
             "HPRB_API_TOKEN" => "good-token"}

      outcome = Harness.run(["--json", "gallery", "list"], env:)

      expected = "{\"galleries\":[{\"id\":7,\"name\":\"a\"}," \
        "{\"id\":1234,\"name\":\"b\"},{\"id\":56,\"name\":\"Äpfel ✓\"}]}\n"
      expect(outcome.to_a).to eq([0, expected, ""])
    end
  end

  it "prints JSON when --json comes after the command" do
    Harness.with_server do |server|
      env = {"HOME" => "/nonexistent",
             "HPRB_URL" => Harness.url_of(server),
             "HPRB_API_TOKEN" => "good-token"}

      outcome = Harness.run(["gallery", "list", "--json"], env:)

      expected = "{\"galleries\":[{\"id\":7,\"name\":\"a\"}," \
        "{\"id\":1234,\"name\":\"b\"},{\"id\":56,\"name\":\"Äpfel ✓\"}]}\n"
      expect(outcome.to_a).to eq([0, expected, ""])
    end
  end

  it "prints an empty list as JSON" do
    Harness.with_server do |server|
      env = {"HOME" => "/nonexistent",
             "HPRB_URL" => Harness.url_of(server),
             "HPRB_API_TOKEN" => "empty-list-token"}

      outcome = Harness.run(["gallery", "list", "--json"], env:)

      expect(outcome.to_a).to eq([0, "{\"galleries\":[]}\n", ""])
    end
  end

  it "keeps only id and name when the server sends more" do
    Harness.with_server do |server|
      env = {"HOME" => "/nonexistent",
             "HPRB_URL" => Harness.url_of(server),
             "HPRB_API_TOKEN" => "extra-keys-token"}

      outcome = Harness.run(["gallery", "list", "--json"], env:)

      expect(outcome.to_a).to eq(
        [0, "{\"galleries\":[{\"id\":1,\"name\":\"a\"}]}\n", ""]
      )
    end
  end

  it "uses the saved login" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        Harness.seed_config(path, Harness.url_of(server), "good-token")

        outcome = Harness.run(["gallery", "list"], env: {"HOME" => home})

        expect([outcome.status, server.requests.size]).to eq([0, 1])
      end
    end
  end

  it "asks for a login and sends nothing when there is no token" do
    Harness.with_home do |home, _path|
      Harness.with_server do |server|
        env = {"HOME" => home, "HPRB_URL" => Harness.url_of(server)}

        outcome = Harness.run(["--json", "gallery", "list"], env:)

        expect([outcome.to_a, server.requests]).to eq(
          [[1, "", "hprb: not logged in; run hprb login\n"], []]
        )
      end
    end
  end

  it "reports a rejected token" do
    Harness.with_server do |server|
      env = {"HOME" => "/nonexistent",
             "HPRB_URL" => Harness.url_of(server),
             "HPRB_API_TOKEN" => "bad"}

      outcome = Harness.run(["gallery", "list"], env:)

      expect([outcome.to_a, server.requests.size]).to eq(
        [[1, "", "hprb: Token is missing or invalid (HTTP 401)\n"], 1]
      )
    end
  end

  it "reports a reply that has no galleries array" do
    Harness.with_server do |server|
      url = Harness.url_of(server)
      env = {"HOME" => "/nonexistent", "HPRB_URL" => url,
             "HPRB_API_TOKEN" => "bad-shape-token"}

      outcome = Harness.run(["gallery", "list"], env:)

      expect([outcome.to_a, server.requests.size]).to eq([
        [1, "", "hprb: unexpected response from #{url}\n"], 1
      ])
    end
  end

  it "reports a reply that is not a JSON object" do
    Harness.with_server do |server|
      url = Harness.url_of(server)
      env = {"HOME" => "/nonexistent", "HPRB_URL" => url,
             "HPRB_API_TOKEN" => "array-token"}

      outcome = Harness.run(["gallery", "list"], env:)

      expect(outcome.to_a).to eq(
        [1, "", "hprb: unexpected response from #{url}\n"]
      )
    end
  end

  it "reports a server error like whoami does" do
    Harness.with_server do |server|
      env = {"HOME" => "/nonexistent",
             "HPRB_URL" => Harness.url_of(server),
             "HPRB_API_TOKEN" => "boom-token"}
      expected = Harness.run(["whoami"], env:).to_a

      gallery = Harness.run(["gallery", "list"], env:)

      expect(gallery.to_a).to eq(expected)
      expect(gallery.status).to eq(1)
    end
  end

  it "reports a refused connection like whoami does" do
    url = "http://127.0.0.1:#{Harness.closed_port}"
    env = {"HOME" => "/nonexistent", "HPRB_URL" => url,
           "HPRB_API_TOKEN" => "good-token"}
    expected = Harness.run(["whoami"], env:).to_a

    gallery = Harness.run(["gallery", "list"], env:)

    expect(gallery.to_a).to eq(expected)
    expect(gallery.stderr).to eq(
      "hprb: cannot reach #{url}: connection refused\n"
    )
  end

  it "prints the gallery usage and exits 2 with no subcommand" do
    outcome = Harness.run(["gallery"])

    expect(outcome.to_a).to eq([
      2, "", "hprb: usage: hprb gallery <command> [options]\n" \
        "commands: list, upload\n"
    ])
  end

  it "exits 2 for an unknown subcommand" do
    outcome = Harness.run(["gallery", "frob"])

    expect(outcome.to_a).to eq(
      [2, "", "hprb: unknown gallery command: frob\n"]
    )
  end

  it "exits 2 for a flag before the subcommand" do
    outcome = Harness.run(["gallery", "--json", "list"])

    expect(outcome.to_a).to eq(
      [2, "", "hprb: unknown gallery command: --json\n"]
    )
  end

  it "exits 2 and sends nothing for an extra argument" do
    Harness.with_server do |server|
      env = {"HOME" => "/nonexistent",
             "HPRB_URL" => Harness.url_of(server),
             "HPRB_API_TOKEN" => "good-token"}

      outcome = Harness.run(["gallery", "list", "extra"], env:)

      expect([outcome.to_a, server.requests]).to eq(
        [[2, "", "hprb: unexpected argument: extra\n"], []]
      )
    end
  end

  it "exits 2 and sends nothing for an unknown flag" do
    Harness.with_server do |server|
      env = {"HOME" => "/nonexistent",
             "HPRB_URL" => Harness.url_of(server),
             "HPRB_API_TOKEN" => "good-token"}

      outcome = Harness.run(["gallery", "list", "--nope"], env:)

      expect([outcome.to_a, server.requests]).to eq(
        [[2, "", "hprb: invalid option: --nope\n"], []]
      )
    end
  end
end

require_relative "../support/harness"

RSpec.describe Hprb::CLI, "project" do
  def env_for(server, token = "good-token")
    {"HOME" => "/nonexistent", "HPRB_URL" => Harness.url_of(server),
     "HPRB_API_TOKEN" => token}
  end

  it "prints one aligned line per project" do
    Harness.with_server do |server|
      outcome = Harness.run(["project", "list"], env: env_for(server))

      expect([outcome.to_a, server.requests]).to eq([
        [0, "INFRA  Infra\nÜ      Äpfel ✓\nHP     Homepage\n", ""],
        [{verb: "GET", path: "/api/issues/projects",
          headers: {"authorization" => "Bearer good-token",
                    "accept" => "application/json"},
          body: ""}]
      ])
    end
  end

  it "prints No projects. for an empty list" do
    Harness.with_server do |server|
      env = env_for(server, "empty-list-token")

      outcome = Harness.run(["project", "list"], env:)

      expect([outcome.to_a, server.requests.size]).to eq(
        [[0, "No projects.\n", ""], 1]
      )
    end
  end

  it "prints JSON for --json before and after the command" do
    Harness.with_server do |server|
      env = env_for(server)

      before = Harness.run(["--json", "project", "list"], env:)
      after = Harness.run(["project", "list", "--json"], env:)

      expected = "{\"projects\":[{\"key\":\"INFRA\",\"name\":\"Infra\"}," \
        "{\"key\":\"Ü\",\"name\":\"Äpfel ✓\"}," \
        "{\"key\":\"HP\",\"name\":\"Homepage\"}]}\n"
      expect([before.to_a, after.to_a]).to eq(
        [[0, expected, ""], [0, expected, ""]]
      )
    end
  end

  it "keeps only key and name when the server sends more" do
    Harness.with_server do |server|
      env = env_for(server, "extra-keys-token")

      outcome = Harness.run(["project", "list", "--json"], env:)

      expect(outcome.to_a).to eq(
        [0, "{\"projects\":[{\"key\":\"A\",\"name\":\"a\"}]}\n", ""]
      )
    end
  end

  it "asks for a login and sends nothing when there is no token" do
    Harness.with_server do |server|
      env = {"HOME" => "/nonexistent", "HPRB_URL" => Harness.url_of(server)}

      outcome = Harness.run(["project", "list"], env:)

      expect([outcome.to_a, server.requests]).to eq(
        [[1, "", "hprb: not logged in; run hprb login\n"], []]
      )
    end
  end

  it "reports a reply that has the wrong shape" do
    Harness.with_server do |server|
      url = Harness.url_of(server)

      outcome = Harness.run(
        ["project", "list"], env: env_for(server, "bad-shape-token")
      )

      expect(outcome.to_a).to eq(
        [1, "", "hprb: unexpected response from #{url}\n"]
      )
    end
  end

  it "exits 2 and sends nothing for an extra argument" do
    Harness.with_server do |server|
      outcome = Harness.run(
        ["project", "list", "extra"], env: env_for(server)
      )

      expect([outcome.to_a, server.requests]).to eq(
        [[2, "", "hprb: unexpected argument: extra\n"], []]
      )
    end
  end

  it "prints the project usage and exits 2 with no subcommand" do
    outcome = Harness.run(["project"])

    expect(outcome.to_a).to eq([
      2, "", "hprb: usage: hprb project <command> [options]\n" \
        "commands: list\n"
    ])
  end

  it "exits 2 for an unknown subcommand" do
    outcome = Harness.run(["project", "frob"])

    expect(outcome.to_a).to eq(
      [2, "", "hprb: unknown project command: frob\n"]
    )
  end
end

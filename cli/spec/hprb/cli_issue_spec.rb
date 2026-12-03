require_relative "../support/harness"

RSpec.describe Hprb::CLI, "issue" do
  def env_for(server, token = "good-token")
    {"HOME" => "/nonexistent", "HPRB_URL" => Harness.url_of(server),
     "HPRB_API_TOKEN" => token}
  end

  def json_line
    "{\"issue\":{\"identifier\":\"INFRA-1\"," \
    "\"title\":\"Fix Äpfel ✓\",\"status\":\"in_progress\"," \
    "\"project_key\":\"INFRA\"," \
    "\"pr_url\":\"https://github.com/o/r/pull/1\"," \
    "\"description\":\"<div>One<br>Two</div>\"," \
    "\"description_text\":\"One\\nTwo\\n\\nThree\"}}\n"
  end

  it "prints the heading, status, PR and description" do
    Harness.with_server do |server|
      outcome = Harness.run(["issue", "view", "INFRA-1"], env: env_for(server))

      expect([outcome.to_a, server.requests]).to eq([
        [0, "INFRA-1  Fix Äpfel ✓\nStatus: in_progress\n" \
          "PR: https://github.com/o/r/pull/1\n\nOne\nTwo\n\nThree\n", ""],
        [{path: "/api/issues/INFRA-1",
          headers: {"authorization" => "Bearer good-token",
                    "accept" => "application/json"}}]
      ])
    end
  end

  it "leaves out the PR line and the description when they are empty" do
    Harness.with_server do |server|
      outcome = Harness.run(["issue", "view", "INFRA-2"], env: env_for(server))

      expect([outcome.to_a, server.requests.size]).to eq(
        [[0, "INFRA-2  Bare\nStatus: backlog\n", ""], 1]
      )
    end
  end

  it "prints JSON for --json in each position" do
    Harness.with_server do |server|
      env = env_for(server)

      outcomes = [
        ["--json", "issue", "view", "INFRA-1"],
        ["issue", "view", "--json", "INFRA-1"],
        ["issue", "view", "INFRA-1", "--json"]
      ].map { |argv| Harness.run(argv, env:).to_a }

      expect(outcomes).to eq([[0, json_line, ""]] * 3)
    end
  end

  it "drops keys that the server adds" do
    Harness.with_server do |server|
      env = env_for(server, "extra-keys-token")

      outcome = Harness.run(["issue", "view", "INFRA-1", "--json"], env:)

      expect(outcome.to_a).to eq([0, json_line, ""])
    end
  end

  it "sends the identifier as one encoded path segment" do
    Harness.with_server do |server|
      env = env_for(server)

      spaced = Harness.run(["issue", "view", "In-fra x-3"], env:)
      slashed = Harness.run(["issue", "view", "a/b-1"], env:)

      expect([spaced.status, slashed.status]).to eq([0, 0])
      expect(server.requests.map { |request| request[:path] }).to eq(
        ["/api/issues/In-fra%20x-3", "/api/issues/a%2Fb-1"]
      )
    end
  end

  it "reports a missing issue from the server's message" do
    Harness.with_server do |server|
      outcome = Harness.run(["issue", "view", "NOPE-9"], env: env_for(server))

      expect([outcome.to_a, server.requests.size]).to eq(
        [[1, "", "hprb: Issue not found (HTTP 404)\n"], 1]
      )
    end
  end

  it "exits 2 and sends nothing without an identifier" do
    Harness.with_server do |server|
      env = env_for(server)

      none = Harness.run(["issue", "view"], env:)
      empty = Harness.run(["issue", "view", ""], env:)
      flag = Harness.run(["issue", "view", "--json"], env:)

      usage = [2, "", "hprb: usage: hprb issue view IDENTIFIER\n"]
      expect([none.to_a, empty.to_a, flag.to_a]).to eq([usage] * 3)
      expect(server.requests).to eq([])
    end
  end

  it "exits 2 and sends nothing for a second identifier" do
    Harness.with_server do |server|
      env = env_for(server)

      outcome = Harness.run(["issue", "view", "INFRA-1", "INFRA-2"], env:)

      expect([outcome.to_a, server.requests]).to eq(
        [[2, "", "hprb: unexpected argument: INFRA-2\n"], []]
      )
    end
  end

  it "asks for a login and sends nothing when there is no token" do
    Harness.with_server do |server|
      env = {"HOME" => "/nonexistent", "HPRB_URL" => Harness.url_of(server)}

      outcome = Harness.run(["issue", "view", "INFRA-1"], env:)

      expect([outcome.to_a, server.requests]).to eq(
        [[1, "", "hprb: not logged in; run hprb login\n"], []]
      )
    end
  end

  it "reports a reply that has the wrong shape" do
    Harness.with_server do |server|
      url = Harness.url_of(server)

      outcome = Harness.run(
        ["issue", "view", "INFRA-1"], env: env_for(server, "bad-shape-token")
      )

      expect(outcome.to_a).to eq(
        [1, "", "hprb: unexpected response from #{url}\n"]
      )
    end
  end

  it "prints the issue usage and exits 2 with no subcommand" do
    outcome = Harness.run(["issue"])

    expect(outcome.to_a).to eq([
      2, "", "hprb: usage: hprb issue <command> [options]\n" \
        "commands: view\n"
    ])
  end

  it "exits 2 for an unknown subcommand" do
    outcome = Harness.run(["issue", "frob"])

    expect(outcome.to_a).to eq(
      [2, "", "hprb: unknown issue command: frob\n"]
    )
  end
end

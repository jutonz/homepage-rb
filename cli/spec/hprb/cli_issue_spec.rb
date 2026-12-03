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
        "commands: list, view\n"
    ])
  end

  it "exits 2 for an unknown subcommand" do
    outcome = Harness.run(["issue", "frob"])

    expect(outcome.to_a).to eq(
      [2, "", "hprb: unknown issue command: frob\n"]
    )
  end

  describe "list" do
    def list_json
      "#{JSON.generate({"issues" => Parity::StubServer::LIST_ISSUES})}\n"
    end

    def paths(server)
      server.requests.map { |request| request[:path] }
    end

    it "prints one aligned line per issue" do
      Harness.with_server do |server|
        outcome = Harness.run(["issue", "list"], env: env_for(server))

        expect([outcome.to_a, server.requests]).to eq([
          [0, "INFRA-12  in_progress  Rotate Äpfel\n" \
            "HP-3      backlog      Bare\n" \
            "Ü-1       done         Closed\n", ""],
          [{path: "/api/issues",
            headers: {"authorization" => "Bearer good-token",
                      "accept" => "application/json"}}]
        ])
      end
    end

    it "prints No issues. for an empty list" do
      Harness.with_server do |server|
        env = env_for(server, "empty-list-token")

        outcome = Harness.run(["issue", "list"], env:)

        expect([outcome.to_a, server.requests.size]).to eq(
          [[0, "No issues.\n", ""], 1]
        )
      end
    end

    it "prints JSON for --json in each position" do
      Harness.with_server do |server|
        env = env_for(server)

        outcomes = [
          ["--json", "issue", "list"],
          ["issue", "list", "--json"],
          ["issue", "list", "--json", "--all"]
        ].map { |argv| Harness.run(argv, env:).to_a }

        expect(outcomes).to eq([[0, list_json, ""]] * 3)
      end
    end

    it "drops keys that the server adds" do
      Harness.with_server do |server|
        env = env_for(server, "extra-keys-token")

        outcome = Harness.run(["issue", "list", "--json"], env:)

        expect(outcome.to_a).to eq([
          0, "{\"issues\":[{\"identifier\":\"INFRA-1\"," \
            "\"title\":\"Fix Äpfel ✓\",\"status\":\"in_progress\"," \
            "\"project_key\":\"INFRA\"," \
            "\"pr_url\":\"https://github.com/o/r/pull/1\"," \
            "\"description\":\"<div>One<br>Two</div>\"," \
            "\"description_text\":\"One\\nTwo\\n\\nThree\"}]}\n", ""
        ])
      end
    end

    it "sends each filter in a fixed order, form-encoded" do
      Harness.with_server do |server|
        env = env_for(server)
        argvs = [
          ["issue", "list", "--project", "INFRA"],
          ["issue", "list", "--status", "done"],
          ["issue", "list", "--all"],
          ["issue", "list", "--status", "ready,in_review",
            "--project", "In-fra x"],
          ["issue", "list", "--all", "--project", "a/b&c=d"]
        ]

        statuses = argvs.map { |argv| Harness.run(argv, env:).status }

        expect(statuses).to eq([0] * 5)
        expect(paths(server)).to eq([
          "/api/issues?project=INFRA",
          "/api/issues?status=done",
          "/api/issues?all=true",
          "/api/issues?project=In-fra+x&status=ready%2Cin_review",
          "/api/issues?project=a%2Fb%26c%3Dd&all=true"
        ])
      end
    end

    it "exits 2 and sends nothing for a usage error" do
      Harness.with_server do |server|
        env = env_for(server)

        outcomes = [
          ["--all", "--status", "done"], ["extra"], ["--status"],
          ["--project"], ["--nope"]
        ].map { |args| Harness.run(["issue", "list", *args], env:).to_a }

        expect(outcomes).to eq([
          [2, "", "hprb: --all and --status cannot be used together\n"],
          [2, "", "hprb: unexpected argument: extra\n"],
          [2, "", "hprb: missing argument: --status\n"],
          [2, "", "hprb: missing argument: --project\n"],
          [2, "", "hprb: invalid option: --nope\n"]
        ])
        expect(server.requests).to eq([])
      end
    end

    it "reports the server's message for an unknown project or status" do
      Harness.with_server do |server|
        env = env_for(server)
        list = "backlog, ready, in_progress, in_review, done, cancelled"

        project = Harness.run(["issue", "list", "--project", "NOPE"], env:)
        status = Harness.run(["issue", "list", "--status", "bogus"], env:)

        expect([project.to_a, status.to_a]).to eq([
          [1, "", "hprb: Project not found (HTTP 404)\n"],
          [1, "", "hprb: Unknown status \"bogus\"; use one of #{list} " \
            "(HTTP 422)\n"]
        ])
        expect(server.requests.size).to eq(2)
      end
    end

    it "reports a rejected token, with or without flags" do
      Harness.with_server do |server|
        env = env_for(server, "bad")

        outcomes = [
          ["issue", "list"], ["--json", "issue", "list"],
          ["issue", "list", "--project", "INFRA", "--all"]
        ].map { |argv| Harness.run(argv, env:).to_a }

        expect(outcomes).to eq(
          [[1, "", "hprb: Token is missing or invalid (HTTP 401)\n"]] * 3
        )
        expect(server.requests.size).to eq(3)
      end
    end

    it "asks for a login and sends nothing when there is no token" do
      Harness.with_server do |server|
        env = {"HOME" => "/nonexistent", "HPRB_URL" => Harness.url_of(server)}

        outcome = Harness.run(["issue", "list"], env:)

        expect([outcome.to_a, server.requests]).to eq(
          [[1, "", "hprb: not logged in; run hprb login\n"], []]
        )
      end
    end

    it "reports a reply that has the wrong shape" do
      Harness.with_server do |server|
        url = Harness.url_of(server)

        outcome = Harness.run(
          ["issue", "list"], env: env_for(server, "bad-shape-token")
        )

        expect(outcome.to_a).to eq(
          [1, "", "hprb: unexpected response from #{url}\n"]
        )
      end
    end
  end
end

require_relative "../support/harness"

RSpec.describe Hprb::CLI, "issue link" do
  def usage
    "hprb: usage: hprb issue link add IDENTIFIER " \
      "blocks|blocked_by|related|duplicate_of|duplicated_by OTHER\n"
  end

  it "adds a blocks link and prints the sentence" do
    Harness.with_server do |server|
      argv = ["issue", "link", "add", "INFRA-1", "blocks", "INFRA-2"]

      outcome = Harness.run(argv, env: Harness.env_for(server))

      expect([outcome.to_a, Harness.sent_requests(server)]).to eq([
        [0, "INFRA-1 blocks INFRA-2\n", ""],
        [["POST", "/api/issues/INFRA-1/links",
          "{\"type\":\"blocks\",\"issue\":\"INFRA-2\"}"]]
      ])
    end
  end

  it "adds a blocked_by and a related link with their sentences" do
    Harness.with_server do |server|
      env = Harness.env_for(server)

      blocked = Harness.run(
        ["issue", "link", "add", "INFRA-1", "blocked_by", "INFRA-2"], env:
      )
      related = Harness.run(
        ["issue", "link", "add", "INFRA-1", "related", "INFRA-2"], env:
      )

      expect([blocked.to_a, related.to_a]).to eq([
        [0, "INFRA-1 is blocked by INFRA-2\n", ""],
        [0, "INFRA-1 is related to INFRA-2\n", ""]
      ])
      expect(server.requests.map { |request| request[:body] }).to eq([
        "{\"type\":\"blocked_by\",\"issue\":\"INFRA-2\"}",
        "{\"type\":\"related\",\"issue\":\"INFRA-2\"}"
      ])
    end
  end

  it "adds duplicate_of and duplicated_by links with their sentences" do
    Harness.with_server do |server|
      env = Harness.env_for(server)

      duplicate = Harness.run(
        ["issue", "link", "add", "INFRA-1", "duplicate_of", "infra-2"], env:
      )
      original = Harness.run(
        ["issue", "link", "add", "INFRA-1", "duplicated_by", "INFRA-2"],
        env:
      )

      expect([duplicate.to_a, original.to_a]).to eq([
        [0, "INFRA-1 is a duplicate of infra-2\n", ""],
        [0, "INFRA-1 is duplicated by INFRA-2\n", ""]
      ])
      expect(server.requests.map { |request| request[:body] }).to eq([
        "{\"type\":\"duplicate_of\",\"issue\":\"infra-2\"}",
        "{\"type\":\"duplicated_by\",\"issue\":\"INFRA-2\"}"
      ])
    end
  end

  it "prints a duplicate link as JSON" do
    Harness.with_server do |server|
      argv = ["issue", "link", "add", "INFRA-1", "duplicated_by", "INFRA-2",
        "--json"]

      outcome = Harness.run(argv, env: Harness.env_for(server))

      expect(outcome.to_a).to eq([
        0, "{\"link\":{\"type\":\"duplicated_by\",\"issue\":" \
          "{\"identifier\":\"INFRA-2\",\"title\":\"Other\"," \
          "\"status\":\"backlog\"}}}\n", ""
      ])
    end
  end

  it "prints the identifiers as typed" do
    Harness.with_server do |server|
      argv = ["issue", "link", "add", "INFRA-2", "blocks", "infra-1"]

      outcome = Harness.run(argv, env: Harness.env_for(server))

      expect(outcome.to_a).to eq([0, "INFRA-2 blocks infra-1\n", ""])
    end
  end

  it "prints the link as JSON in each position" do
    Harness.with_server do |server|
      env = Harness.env_for(server)
      json = "{\"link\":{\"type\":\"related\",\"issue\":" \
        "{\"identifier\":\"INFRA-2\",\"title\":\"Other\"," \
        "\"status\":\"backlog\"}}}\n"
      tail = ["issue", "link", "add", "INFRA-1", "related", "INFRA-2"]

      outcomes = [["--json", *tail], [*tail, "--json"]].map do |argv|
        Harness.run(argv, env:).to_a
      end

      expect(outcomes).to eq([[0, json, ""]] * 2)
    end
  end

  it "sends the identifier as one encoded path segment" do
    Harness.with_server do |server|
      argv = ["issue", "link", "add", "a/b-1", "blocks", "INFRA-2"]

      Harness.run(argv, env: Harness.env_for(server))

      expect(Harness.sent_requests(server).map { |request| request[1] }).to eq(
        ["/api/issues/a%2Fb-1/links"]
      )
    end
  end

  it "exits 2 and sends nothing for an unknown type" do
    Harness.with_server do |server|
      env = Harness.env_for(server)

      types = ["blocked-by", "parent", "", "BLOCKS", "duplicate"]
      outcomes = types.map do |type|
        argv = ["issue", "link", "add", "INFRA-1", type, "INFRA-2"]
        Harness.run(argv, env:).to_a
      end

      expect(outcomes).to eq([[2, "", usage]] * 5)
      expect(server.requests).to eq([])
    end
  end

  it "exits 2 and sends nothing without an identifier, type or other" do
    Harness.with_server do |server|
      env = Harness.env_for(server)

      outcomes = [
        ["issue", "link", "add"], ["issue", "link", "add", "INFRA-1"],
        ["issue", "link", "add", "INFRA-1", "blocks"],
        ["issue", "link", "add", "", "blocks", "INFRA-2"],
        ["issue", "link", "add", "INFRA-1", "blocks", ""]
      ].map { |argv| Harness.run(argv, env:).to_a }

      expect(outcomes).to eq([[2, "", usage]] * 5)
      expect(server.requests).to eq([])
    end
  end

  it "exits 2 and sends nothing for an extra argument" do
    Harness.with_server do |server|
      argv = ["issue", "link", "add", "INFRA-1", "blocks", "INFRA-2", "X-3"]

      outcome = Harness.run(argv, env: Harness.env_for(server))

      expect([outcome.to_a, server.requests]).to eq(
        [[2, "", "hprb: unexpected argument: X-3\n"], []]
      )
    end
  end

  it "prints the message of a self-link and exits 1" do
    Harness.with_server do |server|
      argv = ["issue", "link", "add", "INFRA-1", "blocks", "INFRA-1"]

      outcome = Harness.run(argv, env: Harness.env_for(server))

      expect([outcome.to_a, server.requests.size]).to eq(
        [[1, "", "hprb: Issue cannot link to itself\n"], 1]
      )
    end
  end

  it "refuses an issue that is not UTF-8 and sends nothing" do
    Harness.with_server do |server|
      env = Harness.env_for(server)

      outcome = Harness.run(
        ["issue", "link", "add", "INFRA-1", "blocks", "\xff".b], env:
      )

      expect([outcome.to_a, server.requests]).to eq(
        [[1, "", "hprb: issue is not valid UTF-8\n"], []]
      )
    end
  end

  it "checks the type before the bytes of the other issue" do
    Harness.with_server do |server|
      argv = ["issue", "link", "add", "INFRA-1", "\xff".b, "INFRA-2"]

      outcome = Harness.run(argv, env: Harness.env_for(server))

      expect([outcome.to_a, server.requests]).to eq([[2, "", usage], []])
    end
  end

  it "asks for a login and sends nothing when there is no token" do
    Harness.with_server do |server|
      env = Harness.env_for(server).except("HPRB_API_TOKEN")
      argv = ["issue", "link", "add", "INFRA-1", "blocks", "INFRA-2"]

      outcome = Harness.run(argv, env:)

      expect([outcome.to_a, server.requests]).to eq(
        [[1, "", "hprb: not logged in; run hprb login\n"], []]
      )
    end
  end

  it "reports a reply that has the wrong shape" do
    Harness.with_server do |server|
      url = Harness.url_of(server)
      argv = ["issue", "link", "add", "INFRA-1", "blocks", "INFRA-2"]

      env = Harness.env_for(server, "bad-shape-token")

      outcome = Harness.run(argv, env:)

      expect([outcome.to_a, server.requests.size]).to eq(
        [[1, "", "hprb: unexpected response from #{url}\n"], 1]
      )
    end
  end

  it "prints the link usage and exits 2 with no subcommand" do
    outcome = Harness.run(["issue", "link"])

    expect(outcome.to_a).to eq([
      2, "", "hprb: usage: hprb issue link <command> [options]\n" \
        "commands: add\n"
    ])
  end

  it "exits 2 for an unknown subcommand" do
    outcome = Harness.run(["issue", "link", "frob"])

    expect(outcome.to_a).to eq([
      2, "", "hprb: unknown issue link command: frob\n" \
        "usage: hprb issue link <command> [options]\ncommands: add\n"
    ])
  end
end

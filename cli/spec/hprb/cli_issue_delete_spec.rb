require_relative "../support/harness"

RSpec.describe Hprb::CLI, "issue delete" do
  def usage
    "hprb: #{Hprb::Help.usage("issue delete")}\n"
  end

  def json_of(issue)
    "#{JSON.generate({"issue" => issue})}\n"
  end

  it "sends an empty DELETE, prints nothing and exits 0" do
    Harness.with_server do |server|
      argv = ["issue", "delete", "INFRA-1"]

      outcome = Harness.run(argv, env: Harness.env_for(server))

      expect([outcome.to_a, Harness.sent_requests(server)]).to eq(
        [[0, "", ""], [["DELETE", "/api/issues/INFRA-1", ""]]]
      )
    end
  end

  it "prints the deleted issue as JSON in each position" do
    Harness.with_server do |server|
      env = Harness.env_for(server)

      outcomes = [
        ["issue", "delete", "INFRA-1", "--json"],
        ["issue", "delete", "--json", "INFRA-1"],
        ["--json", "issue", "delete", "INFRA-1"]
      ].map { |argv| Harness.run(argv, env:).to_a }

      expected = json_of(Parity::StubServer::ISSUE)
      expect(outcomes).to eq([[0, expected, ""]] * 3)
      expect(expected.count("\n")).to eq(1)
    end
  end

  it "prints null for a missing PR and parent and [] for no labels" do
    Harness.with_server do |server|
      argv = ["issue", "delete", "INFRA-2", "--json"]

      outcome = Harness.run(argv, env: Harness.env_for(server))

      expect(outcome.to_a).to eq(
        [0, json_of(Parity::StubServer::BARE_ISSUE), ""]
      )
      expect(JSON.parse(outcome.stdout)["issue"].values_at(
        "pr_url", "parent", "labels"
      )).to eq([nil, nil, []])
    end
  end

  it "sends the identifier as one encoded segment" do
    Harness.with_server do |server|
      env = Harness.env_for(server)

      outcomes = [
        ["issue", "delete", "a/b-1"],
        ["issue", "delete", "In-fra x-3"],
        ["issue", "delete", "INFRA?-1%"]
      ].map { |argv| Harness.run(argv, env:).to_a }

      paths = Harness.sent_requests(server).map { |request| request[1] }
      expect([outcomes.map(&:first), paths]).to eq([
        [0, 0, 1],
        ["/api/issues/a%2Fb-1", "/api/issues/In-fra%20x-3",
          "/api/issues/INFRA%3F-1%25"]
      ])
    end
  end

  it "prints the message of an unknown issue and exits 1" do
    Harness.with_server do |server|
      env = Harness.env_for(server)

      outcomes = [
        ["issue", "delete", "NOPE-9"],
        ["issue", "delete", "NOPE-9", "--json"]
      ].map { |argv| Harness.run(argv, env:).to_a }

      paths = Harness.sent_requests(server).map { |request| request[1] }
      expect(outcomes).to eq(
        [[1, "", "hprb: Issue not found (HTTP 404)\n"]] * 2
      )
      expect(paths).to eq(["/api/issues/NOPE-9"] * 2)
    end
  end

  it "exits 2 and sends nothing without an identifier" do
    Harness.with_server do |server|
      env = Harness.env_for(server)

      outcomes = [
        ["issue", "delete"],
        ["issue", "delete", "--json"],
        ["issue", "delete", ""]
      ].map { |argv| Harness.run(argv, env:).to_a }

      expect(outcomes).to eq([[2, "", usage]] * 3)
      expect(server.requests).to eq([])
    end
  end

  it "exits 2 and sends nothing for an extra argument" do
    Harness.with_server do |server|
      env = Harness.env_for(server)

      outcomes = [
        ["issue", "delete", "INFRA-1", "extra"],
        ["issue", "delete", "INFRA-1", "INFRA-2"]
      ].map { |argv| Harness.run(argv, env:).to_a }

      expect(outcomes).to eq([
        [2, "", "hprb: unexpected argument: extra\n"],
        [2, "", "hprb: unexpected argument: INFRA-2\n"]
      ])
      expect(server.requests).to eq([])
    end
  end

  it "exits 2 and sends nothing for an option that asks for a prompt" do
    Harness.with_server do |server|
      env = Harness.env_for(server)

      outcomes = ["--yes", "--force"].map do |flag|
        Harness.run(["issue", "delete", "INFRA-1", flag], env:).to_a
      end

      expect(outcomes).to eq([
        [2, "", "hprb: invalid option: --yes\n"],
        [2, "", "hprb: invalid option: --force\n"]
      ])
      expect(server.requests).to eq([])
    end
  end

  it "deletes without reading stdin" do
    Harness.with_server do |server|
      held = StringIO.new("never read")
      closed = StringIO.new("")
      out = StringIO.new

      statuses = [held, closed].map do |stdin|
        Hprb::CLI
          .new(Harness.env_for(server), stdin, out, StringIO.new)
          .run(["issue", "delete", "INFRA-1"])
      end

      expect([statuses, out.string, held.pos, server.requests.size])
        .to eq([[0, 0], "", 0, 2])
    end
  end

  it "asks for a login and sends nothing without a token" do
    Harness.with_server do |server|
      env = {"HOME" => "/nonexistent", "HPRB_URL" => Harness.url_of(server)}
      err = StringIO.new

      status = Hprb::CLI.new(env, StringIO.new, StringIO.new, err)
        .run(["issue", "delete", "INFRA-1"])

      expect([status, err.string, server.requests]).to eq(
        [1, "hprb: not logged in; run hprb login\n", []]
      )
    end
  end

  it "reports a reply that has the wrong shape, with or without --json" do
    Harness.with_server do |server|
      url = Harness.url_of(server)
      env = Harness.env_for(server, "bad-shape-token")

      outcomes = [
        ["issue", "delete", "INFRA-1"],
        ["issue", "delete", "INFRA-1", "--json"]
      ].map { |argv| Harness.run(argv, env:).to_a }

      expect([outcomes, server.requests.size]).to eq([
        [[1, "", "hprb: unexpected response from #{url}\n"]] * 2, 2
      ])
    end
  end

  it "prints the help page and sends nothing for the help flag" do
    Harness.with_server do |server|
      env = Harness.env_for(server)

      outcomes = [
        ["issue", "delete", "--help"],
        ["issue", "delete", "-h"],
        ["issue", "delete", "INFRA-1", "--help"]
      ].map { |argv| Harness.run(argv, env:).to_a }

      page = "#{Hprb::Help.text("issue delete")}\n"
      expect(outcomes).to eq([[0, page, ""]] * 3)
      expect(page).to start_with("usage: hprb issue delete IDENTIFIER\n")
      expect(server.requests).to eq([])
    end
  end
end

require_relative "../support/harness"

RSpec.describe Hprb::CLI, "label" do
  describe "list" do
    it "prints one name per line" do
      Harness.with_server do |server|
        outcome = Harness.run(["label", "list"], env: Harness.env_for(server))

        expect([outcome.to_a, Harness.sent_requests(server)]).to eq(
          [[0, "A\nB, C\n", ""], [["GET", "/api/issues/labels", ""]]]
        )
      end
    end

    it "says there are no labels" do
      Harness.with_server do |server|
        outcome = Harness.run(
          ["label", "list"], env: Harness.env_for(server, "empty-list-token")
        )

        expect(outcome.to_a).to eq([0, "No labels.\n", ""])
      end
    end

    it "prints an empty array as JSON when there are no labels" do
      Harness.with_server do |server|
        outcome = Harness.run(
          ["label", "list", "--json"],
          env: Harness.env_for(server, "empty-list-token")
        )

        expect(outcome.to_a).to eq([0, "{\"labels\":[]}\n", ""])
      end
    end

    it "prints JSON in each position" do
      Harness.with_server do |server|
        json = "{\"labels\":[{\"name\":\"A\"},{\"name\":\"B, C\"}]}\n"

        outcomes = [["--json", "label", "list"], ["label", "list", "--json"]]
          .map { |argv| Harness.run(argv, env: Harness.env_for(server)).to_a }

        expect(outcomes).to eq([[0, json, ""]] * 2)
      end
    end

    it "exits 2 and sends nothing for an extra argument" do
      Harness.with_server do |server|
        outcome = Harness.run(
          ["label", "list", "extra"], env: Harness.env_for(server)
        )

        expect([outcome.to_a, server.requests]).to eq(
          [[2, "", "hprb: unexpected argument: extra\n"], []]
        )
      end
    end

    it "asks for a login and sends nothing when there is no token" do
      Harness.with_server do |server|
        env = Harness.env_for(server).except("HPRB_API_TOKEN")

        outcome = Harness.run(["label", "list"], env:)

        expect([outcome.to_a, server.requests]).to eq(
          [[1, "", "hprb: not logged in; run hprb login\n"], []]
        )
      end
    end

    it "reports a reply that has the wrong shape" do
      Harness.with_server do |server|
        url = Harness.url_of(server)

        outcome = Harness.run(
          ["label", "list"], env: Harness.env_for(server, "bad-shape-token")
        )

        expect(outcome.to_a).to eq(
          [1, "", "hprb: unexpected response from #{url}\n"]
        )
      end
    end
  end

  describe "create" do
    it "creates the label and prints its name" do
      Harness.with_server do |server|
        outcome = Harness.run(
          ["label", "create", "New Äpfel"], env: Harness.env_for(server)
        )

        expect([outcome.to_a, Harness.sent_requests(server)]).to eq([
          [0, "New Äpfel\n", ""],
          [["POST", "/api/issues/labels", "{\"name\":\"New Äpfel\"}"]]
        ])
      end
    end

    it "prints the label as JSON in each position" do
      Harness.with_server do |server|
        env = Harness.env_for(server)

        outcomes = [
          ["--json", "label", "create", "New"],
          ["label", "create", "--json", "New"],
          ["label", "create", "New", "--json"]
        ].map { |argv| Harness.run(argv, env:).to_a }

        json = "{\"label\":{\"name\":\"New\"}}\n"
        expect(outcomes).to eq([[0, json, ""]] * 3)
      end
    end

    it "prints the message of a name that exists in another case" do
      Harness.with_server do |server|
        outcome = Harness.run(
          ["label", "create", "a"], env: Harness.env_for(server)
        )

        expect([outcome.to_a, server.requests.size]).to eq(
          [[1, "", "hprb: Name has already been taken\n"], 1]
        )
      end
    end

    it "exits 2 and sends nothing without a name" do
      Harness.with_server do |server|
        env = Harness.env_for(server)

        outcomes = [["label", "create"], ["label", "create", ""]]
          .map { |argv| Harness.run(argv, env:).to_a }

        usage = "hprb: usage: hprb label create NAME\n"
        expect(outcomes).to eq([[2, "", usage]] * 2)
        expect(server.requests).to eq([])
      end
    end

    it "exits 2 and sends nothing for a second name" do
      Harness.with_server do |server|
        outcome = Harness.run(
          ["label", "create", "One", "Two"], env: Harness.env_for(server)
        )

        expect([outcome.to_a, server.requests]).to eq(
          [[2, "", "hprb: unexpected argument: Two\n"], []]
        )
      end
    end

    it "refuses a name that is not UTF-8 and sends nothing" do
      Harness.with_server do |server|
        outcome = Harness.run(
          ["label", "create", "\xff".b], env: Harness.env_for(server)
        )

        expect([outcome.to_a, server.requests]).to eq(
          [[1, "", "hprb: name is not valid UTF-8\n"], []]
        )
      end
    end

    it "asks for a login and sends nothing when there is no token" do
      Harness.with_server do |server|
        env = Harness.env_for(server).except("HPRB_API_TOKEN")

        outcome = Harness.run(["label", "create", "New"], env:)

        expect([outcome.to_a, server.requests]).to eq(
          [[1, "", "hprb: not logged in; run hprb login\n"], []]
        )
      end
    end

    it "reports a reply that has the wrong shape" do
      Harness.with_server do |server|
        url = Harness.url_of(server)

        outcome = Harness.run(
          ["label", "create", "New"],
          env: Harness.env_for(server, "bad-shape-token")
        )

        expect([outcome.to_a, server.requests.size]).to eq(
          [[1, "", "hprb: unexpected response from #{url}\n"], 1]
        )
      end
    end
  end

  it "prints the label usage and exits 2 with no subcommand" do
    outcome = Harness.run(["label"])

    expect(outcome.to_a).to eq([
      2, "", "hprb: usage: hprb label <command> [options]\n" \
        "commands: create, list\n"
    ])
  end

  it "exits 2 for an unknown subcommand" do
    outcome = Harness.run(["label", "frob"])

    expect(outcome.to_a).to eq([
      2, "", "hprb: unknown label command: frob\n" \
        "usage: hprb label <command> [options]\ncommands: create, list\n"
    ])
  end
end

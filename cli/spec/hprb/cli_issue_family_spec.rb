require_relative "../support/harness"

RSpec.describe Hprb::CLI, "issue labels and parent" do
  def created
    Harness.created("INFRA")
  end

  def updated
    Harness.updated
  end

  def create_args(*extra)
    ["issue", "create", "--project", "INFRA", "--title", "T", *extra]
  end

  def update_args(*extra)
    ["issue", "update", "INFRA-1", *extra]
  end

  def bodies(server)
    writes = server.requests.reject { |request| request[:verb] == "GET" }
    writes.map { |request| JSON.parse(request[:body]) }
  end

  def sent(server)
    server.requests.map { |request| [request[:verb], request[:path]] }
  end

  def conflict
    "hprb: --add-label and --remove-label both name X\n"
  end

  describe "create" do
    it "sends each --label as one name and prints the labels" do
      Harness.with_server do |server|
        argv = create_args("--label", "A", "--label", "B, C")

        outcome = Harness.run(argv, env: Harness.env_for(server))

        expect([outcome.to_a, bodies(server)]).to eq([
          [0, "#{created}Labels: A, B, C\n", ""],
          [{"project" => "INFRA", "title" => "T",
            "labels" => ["A", "B, C"]}]
        ])
      end
    end

    it "sends --parent and prints the parent" do
      Harness.with_server do |server|
        argv = create_args("--parent", "INFRA-9")

        outcome = Harness.run(argv, env: Harness.env_for(server))

        expect([outcome.to_a, bodies(server)]).to eq([
          [0, "#{created}Parent: INFRA-9\n", ""],
          [{"project" => "INFRA", "title" => "T", "parent" => "INFRA-9"}]
        ])
      end
    end

    it "prints the identifier, the parent, then the labels" do
      Harness.with_server do |server|
        argv = create_args("--label", "A", "--parent", "INFRA-9")

        outcome = Harness.run(argv, env: Harness.env_for(server))

        expect(outcome.to_a).to eq(
          [0, "#{created}Parent: INFRA-9\nLabels: A\n", ""]
        )
      end
    end

    it "puts the parent and the labels in the JSON" do
      Harness.with_server do |server|
        argv = create_args("--label", "A", "--parent", "INFRA-9", "--json")

        outcome = Harness.run(argv, env: Harness.env_for(server))

        expect(outcome.to_a).to eq([
          0, "{\"issue\":{\"identifier\":\"INFRA-42\",\"title\":\"T\"," \
            "\"status\":\"backlog\",\"project_key\":\"INFRA\"," \
            "\"pr_url\":null,\"description\":\"\"," \
            "\"parent\":\"INFRA-9\",\"labels\":[\"A\"]," \
            "\"url\":\"#{Parity::StubServer::CREATED_URL}\"}}\n", ""
        ])
      end
    end

    it "prints the message of an unknown label and creates nothing" do
      Harness.with_server do |server|
        outcome = Harness.run(
          create_args("--label", "UNKNOWN"), env: Harness.env_for(server)
        )

        expect([outcome.to_a, server.requests.size]).to eq(
          [[1, "", "hprb: Unknown Label: UNKNOWN\n"], 1]
        )
      end
    end

    it "prints the message of an unknown parent" do
      Harness.with_server do |server|
        outcome = Harness.run(
          create_args("--parent", "NOPE-1"), env: Harness.env_for(server)
        )

        expect(outcome.to_a).to eq([1, "", "hprb: Parent not found\n"])
      end
    end

    it "refuses a label that is not UTF-8 and sends nothing" do
      Harness.with_server do |server|
        outcome = Harness.run(
          create_args("--label", "A", "--label", "\xff".b),
          env: Harness.env_for(server)
        )

        expect([outcome.to_a, server.requests]).to eq(
          [[1, "", "hprb: labels is not valid UTF-8\n"], []]
        )
      end
    end

    it "sends neither key when neither flag is given" do
      Harness.with_server do |server|
        Harness.run(create_args, env: Harness.env_for(server))

        expect(bodies(server)).to eq([{"project" => "INFRA", "title" => "T"}])
      end
    end
  end

  describe "update" do
    it "adds a label and keeps every other label" do
      Harness.with_server do |server|
        outcome = Harness.run(
          update_args("--add-label", "D"), env: Harness.env_for(server)
        )

        expect([outcome.to_a, sent(server)]).to eq([
          [0, "#{updated}Parent: INFRA-9\nLabels: A, B, C, D\n", ""],
          [["GET", "/api/issues/INFRA-1"], ["PATCH", "/api/issues/INFRA-1"]]
        ])
        expect(bodies(server).last).to eq({"labels" => ["A", "B, C", "D"]})
      end
    end

    it "keeps the set when the added label exists in another case" do
      Harness.with_server do |server|
        outcome = Harness.run(
          update_args("--add-label", "a"), env: Harness.env_for(server)
        )

        expect(outcome.status).to eq(0)
        expect(bodies(server).last).to eq({"labels" => ["A", "B, C"]})
      end
    end

    it "removes a label and keeps every other label" do
      Harness.with_server do |server|
        outcome = Harness.run(
          update_args("--remove-label", "A"), env: Harness.env_for(server)
        )

        expect([outcome.to_a, bodies(server).last]).to eq([
          [0, "#{updated}Parent: INFRA-9\nLabels: B, C\n", ""],
          {"labels" => ["B, C"]}
        ])
      end
    end

    it "keeps the set when the label to remove is absent" do
      Harness.with_server do |server|
        outcome = Harness.run(
          update_args("--remove-label", "Z"), env: Harness.env_for(server)
        )

        expect(outcome.status).to eq(0)
        expect(bodies(server).last).to eq({"labels" => ["A", "B, C"]})
      end
    end

    it "leaves no label when every label is removed" do
      Harness.with_server do |server|
        argv = update_args("--remove-label", "A", "--remove-label", "B, C")

        outcome = Harness.run(argv, env: Harness.env_for(server))

        expect([outcome.to_a, bodies(server).last]).to eq([
          [0, "#{updated}Parent: INFRA-9\n", ""], {"labels" => []}
        ])
      end
    end

    it "adds and removes in one update, with other flags" do
      Harness.with_server do |server|
        argv = update_args(
          "--title", "T", "--add-label", "D", "--remove-label", "A"
        )

        Harness.run(argv, env: Harness.env_for(server))

        expect(bodies(server).last).to eq(
          {"title" => "T", "labels" => ["B, C", "D"]}
        )
      end
    end

    it "exits 2 and sends nothing when one name is added and removed" do
      Harness.with_server do |server|
        env = Harness.env_for(server)

        same = Harness.run(
          update_args("--add-label", "X", "--remove-label", "X"), env:
        )
        cased = Harness.run(
          update_args("--add-label", "X", "--remove-label", "x"), env:
        )

        expect([same.to_a, cased.to_a]).to eq([[2, "", conflict]] * 2)
        expect(server.requests).to eq([])
      end
    end

    it "prints the message of an unknown label and keeps the set" do
      Harness.with_server do |server|
        outcome = Harness.run(
          update_args("--add-label", "UNKNOWN"), env: Harness.env_for(server)
        )

        expect([outcome.to_a, sent(server).map(&:first)]).to eq(
          [[1, "", "hprb: Unknown Label: UNKNOWN\n"], ["GET", "PATCH"]]
        )
      end
    end

    it "refuses a label that is not UTF-8 and sends nothing" do
      Harness.with_server do |server|
        env = Harness.env_for(server)

        added = Harness.run(update_args("--add-label", "\xff".b), env:)
        removed = Harness.run(update_args("--remove-label", "\xff".b), env:)

        expect([added.to_a, removed.to_a]).to eq(
          [[1, "", "hprb: labels is not valid UTF-8\n"]] * 2
        )
        expect(server.requests).to eq([])
      end
    end

    it "adds a label name that is tagged as binary" do
      Harness.with_server do |server|
        outcome = Harness.run(
          update_args("--add-label", "Äpfel ✓".b),
          env: Harness.env_for(server)
        )

        expect(outcome.status).to eq(0)
        expect(bodies(server).last).to eq(
          {"labels" => ["A", "B, C", "Äpfel ✓"]}
        )
      end
    end

    it "reads the issue before it changes the labels, and no more" do
      Harness.with_server do |server|
        Harness.run(update_args("--title", "T"), env: Harness.env_for(server))

        expect(sent(server)).to eq([["PATCH", "/api/issues/INFRA-1"]])
      end
    end

    it "sets the parent with one PATCH and no read" do
      Harness.with_server do |server|
        outcome = Harness.run(
          update_args("--parent", "INFRA-9"), env: Harness.env_for(server)
        )

        expect([outcome.to_a, bodies(server), sent(server)]).to eq([
          [0, "#{updated}Parent: INFRA-9\nLabels: A, B, C\n", ""],
          [{"parent" => "INFRA-9"}], [["PATCH", "/api/issues/INFRA-1"]]
        ])
      end
    end

    it "clears the parent with an empty string" do
      Harness.with_server do |server|
        outcome = Harness.run(
          update_args("--parent", ""), env: Harness.env_for(server)
        )

        expect([outcome.to_a, bodies(server)]).to eq([
          [0, "#{updated}Labels: A, B, C\n", ""], [{"parent" => ""}]
        ])
      end
    end

    it "puts the parent and the labels in the JSON" do
      Harness.with_server do |server|
        outcome = Harness.run(
          update_args("--add-label", "D", "--json"),
          env: Harness.env_for(server)
        )

        expect(outcome.stdout).to end_with(
          "\"parent\":\"INFRA-9\",\"labels\":[\"A\",\"B, C\",\"D\"]," \
          "\"url\":\"https://app.example.test/issues/INFRA-1\"}}\n"
        )
        expect(outcome.stdout).not_to include("sub_issues")
      end
    end

    it "refuses a show response without sub_issues for --add-label" do
      Harness.with_server do |server|
        argv = ["issue", "update", "SUB-1", "--add-label", "D"]

        outcome = Harness.run(argv, env: Harness.env_for(server))

        expect([outcome.to_a, sent(server)]).to eq([
          [1, "", "hprb: unexpected response from " \
            "#{Harness.url_of(server)}\n"],
          [["GET", "/api/issues/SUB-1"]]
        ])
      end
    end

    it "prints only the identifier for an issue with neither" do
      Harness.with_server do |server|
        argv = ["issue", "update", "INFRA-2", "--title", "T"]

        outcome = Harness.run(argv, env: Harness.env_for(server))

        expect([outcome.to_a, server.requests.size]).to eq(
          [[0, Harness.updated(Parity::StubServer::BARE_ISSUE), ""], 1]
        )
      end
    end

    it "prints the message of an unknown parent" do
      Harness.with_server do |server|
        outcome = Harness.run(
          update_args("--parent", "NOPE-1"), env: Harness.env_for(server)
        )

        expect([outcome.to_a, server.requests.size]).to eq(
          [[1, "", "hprb: Parent not found\n"], 1]
        )
      end
    end

    it "accepts each new flag alone" do
      Harness.with_server do |server|
        env = Harness.env_for(server)

        outcomes = [
          ["--parent", "INFRA-9"], ["--add-label", "D"],
          ["--remove-label", "A"]
        ].map { |flags| Harness.run(update_args(*flags), env:).status }

        expect(outcomes).to eq([0, 0, 0])
      end
    end

    it "reports a read that has the wrong shape and sends no write" do
      Harness.with_server do |server|
        url = Harness.url_of(server)

        outcome = Harness.run(
          update_args("--add-label", "D"),
          env: Harness.env_for(server, "bad-shape-token")
        )

        expect([outcome.to_a, sent(server)]).to eq(
          [[1, "", "hprb: unexpected response from #{url}\n"],
            [["GET", "/api/issues/INFRA-1"]]]
        )
      end
    end

    it "rejects a reply without a parent key or with bad labels" do
      Harness.with_server do |server|
        url = Harness.url_of(server)
        env = Harness.env_for(server)

        outcomes = ["BAD-7", "BAD-8", "BAD-9"].map do |identifier|
          Harness.run(["issue", "update", identifier, "--title", "T"], env:)
            .to_a
        end

        expect(outcomes).to eq(
          [[1, "", "hprb: unexpected response from #{url}\n"]] * 3
        )
      end
    end
  end
end

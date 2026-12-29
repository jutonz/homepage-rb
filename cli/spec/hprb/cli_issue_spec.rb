require_relative "../support/harness"

RSpec.describe Hprb::CLI, "issue" do
  def env_for(server, token = "good-token")
    {"HOME" => "/nonexistent", "HPRB_URL" => Harness.url_of(server),
     "HPRB_API_TOKEN" => token}
  end

  def updated
    Harness.updated
  end

  def first_link_json
    "{\"type\":\"blocks\",\"issue\":{\"identifier\":\"INFRA-13\"," \
    "\"title\":\"Deploy Äpfel ✓\",\"status\":\"backlog\"}}"
  end

  def other_links_json
    "{\"type\":\"blocked_by\",\"issue\":{\"identifier\":\"INFRA-9\"," \
    "\"title\":\"Audit\",\"status\":\"done\"}}," \
    "{\"type\":\"related\",\"issue\":{\"identifier\":\"OPS-4\"," \
    "\"title\":\"Vault\",\"status\":\"in_progress\"}}," \
    "{\"type\":\"duplicate_of\",\"issue\":{\"identifier\":\"INFRA-20\"," \
    "\"title\":\"Same bug\",\"status\":\"backlog\"}}," \
    "{\"type\":\"duplicated_by\",\"issue\":{\"identifier\":\"INFRA-21\"," \
    "\"title\":\"Copy\",\"status\":\"ready\"}}," \
    "{\"type\":\"blocks\",\"issue\":{\"identifier\":\"HP-100\"," \
    "\"title\":\"Second blocks\",\"status\":\"ready\"}}," \
    "{\"type\":\"parent\",\"issue\":{\"identifier\":\"X-1\"," \
    "\"title\":\"Unknown type\",\"status\":\"backlog\"}}"
  end

  def first_sub_issue_json
    "{\"identifier\":\"INFRA-14\",\"title\":" \
    "\"Say \\\"hi\\\" \\\\ now\\nthen go\",\"status\":\"done\"}"
  end

  def sub_issues_json
    "#{first_sub_issue_json}," \
    "{\"identifier\":\"INFRA-15\",\"title\":\"Äpfel ✓\"," \
    "\"status\":\"in_progress\"}," \
    "{\"identifier\":\"INFRA-100\",\"title\":\"Dropped\"," \
    "\"status\":\"cancelled\"}"
  end

  def json_line(
    links_json, labels_json = "[\"A\",\"B, C\"]", subs_json = sub_issues_json
  )
    "{\"issue\":{\"identifier\":\"INFRA-1\"," \
    "\"title\":\"Fix Äpfel ✓\",\"status\":\"in_progress\"," \
    "\"project_key\":\"INFRA\"," \
    "\"pr_url\":\"https://github.com/o/r/pull/1\"," \
    "\"description\":\"One\\nTwo\\n\\n- Three\"," \
    "\"parent\":\"INFRA-9\",\"labels\":#{labels_json}," \
    "\"url\":\"https://app.example.test/issues/INFRA-1\"," \
    "\"sub_issues\":[#{subs_json}],\"links\":[#{links_json}]}}\n"
  end

  def full_json_line
    json_line("#{first_link_json},#{other_links_json}")
  end

  it "prints the heading, status, PR, sub-issues, links and description" do
    Harness.with_server do |server|
      outcome = Harness.run(["issue", "view", "INFRA-1"], env: env_for(server))

      expect([outcome.to_a, server.requests]).to eq([
        [0, "INFRA-1  Fix Äpfel ✓\n" \
          "URL: https://app.example.test/issues/INFRA-1\n" \
          "Status: in_progress\n" \
          "PR: https://github.com/o/r/pull/1\n" \
          "Parent: INFRA-9\nLabels: A, B, C\n\n" \
          "Sub-issues (2 of 3 closed):\n" \
          "  INFRA-14   done         Say \"hi\" \\ now\nthen go\n" \
          "  INFRA-15   in_progress  Äpfel ✓\n" \
          "  INFRA-100  cancelled    Dropped\n" \
          "Blocks:\n" \
          "  INFRA-13  backlog      Deploy Äpfel ✓\n" \
          "  HP-100    ready        Second blocks\n" \
          "Blocked by:\n" \
          "  INFRA-9   done         Audit\n" \
          "Related:\n" \
          "  OPS-4     in_progress  Vault\n" \
          "Duplicate of:\n" \
          "  INFRA-20  backlog      Same bug\n" \
          "Duplicated by:\n" \
          "  INFRA-21  ready        Copy\n" \
          "parent:\n" \
          "  X-1       backlog      Unknown type\n" \
          "\nOne\nTwo\n\n- Three\n", ""],
        [{verb: "GET", path: "/api/issues/INFRA-1",
          headers: {"authorization" => "Bearer good-token",
                    "accept" => "application/json"},
          body: ""}]
      ])
    end
  end

  it "leaves out the PR line and the description when they are empty" do
    Harness.with_server do |server|
      outcome = Harness.run(["issue", "view", "INFRA-2"], env: env_for(server))

      expect([outcome.to_a, server.requests.size]).to eq(
        [[0, "INFRA-2  Bare\nURL: http://localhost:3000/issues/INFRA-2\n" \
          "Status: backlog\n", ""], 1]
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

      expect(outcomes).to eq([[0, full_json_line, ""]] * 3)
    end
  end

  it "drops keys that the server adds" do
    Harness.with_server do |server|
      env = env_for(server, "extra-keys-token")

      outcome = Harness.run(["issue", "view", "INFRA-1", "--json"], env:)

      expect(outcome.to_a).to eq(
        [0, json_line(first_link_json, "[]", first_sub_issue_json), ""]
      )
    end
  end

  it "prints the sub-issues, then the description, without links" do
    Harness.with_server do |server|
      outcome = Harness.run(["issue", "view", "INFRA-5"], env: env_for(server))

      expect(outcome.to_a).to eq([
        0, "INFRA-5  Bare\nURL: http://localhost:3000/issues/INFRA-5\n" \
          "Status: backlog\n\nSub-issues (1 of 1 closed):\n" \
          "  INFRA-14  done  Say \"hi\" \\ now\nthen go\n", ""
      ])
    end
  end

  it "prints an empty sub_issues array in the JSON" do
    Harness.with_server do |server|
      outcome = Harness.run(
        ["issue", "view", "INFRA-2", "--json"], env: env_for(server)
      )

      expect(outcome.stdout).to end_with(
        "\"url\":\"http://localhost:3000/issues/INFRA-2\"," \
          "\"sub_issues\":[],\"links\":[]}}\n"
      )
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

      usage = [2, "", "hprb: #{Hprb::Help.usage("issue view")}\n"]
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

  it "rejects a bad links shape and prints nothing else" do
    Harness.with_server do |server|
      url = Harness.url_of(server)
      env = env_for(server)

      outcome = Harness.run(["issue", "view", "BAD-3"], env:)

      expect([outcome.to_a, server.requests.size]).to eq(
        [[1, "", "hprb: unexpected response from #{url}\n"], 1]
      )
    end
  end

  it "rejects a bad sub_issues shape and prints nothing else" do
    Harness.with_server do |server|
      url = Harness.url_of(server)
      env = env_for(server)
      identifiers = (1..10).map { |number| "SUB-#{number}" }

      outcomes = identifiers.map do |identifier|
        Harness.run(["issue", "view", identifier], env:).to_a
      end

      expect(outcomes).to eq(
        [[1, "", "hprb: unexpected response from #{url}\n"]] * 10
      )
      expect(server.requests.size).to eq(10)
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

  it "rejects an issue without a parent key or with bad labels" do
    Harness.with_server do |server|
      url = Harness.url_of(server)
      env = env_for(server)

      outcomes = ["BAD-7", "BAD-8", "BAD-9"].map do |identifier|
        Harness.run(["issue", "view", identifier], env:).to_a
      end

      expect(outcomes).to eq(
        [[1, "", "hprb: unexpected response from #{url}\n"]] * 3
      )
      expect(server.requests.size).to eq(3)
    end
  end

  it "prints no parent or labels line for an issue with neither" do
    Harness.with_server do |server|
      outcome = Harness.run(["issue", "view", "INFRA-3"], env: env_for(server))

      expect(outcome.stdout).to eq(
        "INFRA-3  Bare\nURL: http://localhost:3000/issues/INFRA-3\n" \
          "Status: backlog\n\nBlocks:\n" \
          "  INFRA-13  backlog  Deploy Äpfel ✓\n"
      )
    end
  end

  it "prints the issue usage and exits 2 with no subcommand" do
    outcome = Harness.run(["issue"])

    expect(outcome.to_a).to eq([
      2, "", "hprb: #{Hprb::Help.text("issue")}\n"
    ])
  end

  it "exits 2 for an unknown subcommand" do
    outcome = Harness.run(["issue", "frob"])

    expect(outcome.to_a).to eq([
      2, "", "hprb: unknown issue command: frob\n" \
        "#{Hprb::Help.text("issue")}\n"
    ])
  end

  describe "create" do
    def create_args(*extra)
      ["issue", "create", "--project", "INFRA", "--title", "T", *extra]
    end

    def requests(server)
      server.requests.map do |request|
        request.merge(headers: request[:headers].except("content-length"))
      end
    end

    def post_record(body, token: "good-token")
      {verb: "POST", path: "/api/issues",
       headers: {"authorization" => "Bearer #{token}",
                 "accept" => "application/json",
                 "content-type" => "application/json"},
       body:}
    end

    def bodies(server)
      server.requests.map { |request| JSON.parse(request[:body]) }
    end

    def sent_description(server)
      bodies(server).first["description"]
    end

    def json_issue(status = "in_progress")
      JSON.generate({"issue" => {
        "identifier" => "INFRA-42", "title" => "T", "status" => status,
        "project_key" => "INFRA", "pr_url" => nil, "description" => "",
        "parent" => nil, "labels" => [],
        "url" => Parity::StubServer::CREATED_URL
      }})
    end

    def usage
      "hprb: #{Hprb::Help.usage("issue create")}\n"
    end

    it "posts a JSON body and prints only the identifier" do
      Harness.with_server do |server|
        outcome = Harness.run(create_args, env: env_for(server))

        body = "{\"project\":\"INFRA\",\"title\":\"T\"}"
        expect([outcome.to_a, requests(server)]).to eq(
          [[0, Harness.created("INFRA"), ""], [post_record(body)]]
        )
      end
    end

    it "prints the identifier of the project it was given" do
      Harness.with_server do |server|
        argv = ["issue", "create", "--project", "HP", "--title", "T"]

        outcome = Harness.run(argv, env: env_for(server))

        expect(outcome.to_a).to eq([0, Harness.created("HP"), ""])
      end
    end

    it "prints the issue as JSON when --json comes first" do
      Harness.with_server do |server|
        argv = ["--json", *create_args("--status", "in_progress")]

        outcome = Harness.run(argv, env: env_for(server))

        expect(outcome.to_a).to eq([0, "#{json_issue}\n", ""])
        expect(bodies(server).size).to eq(1)
      end
    end

    it "prints the issue as JSON when --json comes last" do
      Harness.with_server do |server|
        argv = [*create_args("--status", "in_progress"), "--json"]

        outcome = Harness.run(argv, env: env_for(server))

        expect(outcome.to_a).to eq([0, "#{json_issue}\n", ""])
        expect(bodies(server).size).to eq(1)
      end
    end

    it "sends a status key as it is" do
      Harness.with_server do |server|
        Harness.run(create_args("--status", "in_progress"),
          env: env_for(server))

        expect(bodies(server)).to eq([
          {"project" => "INFRA", "title" => "T", "status" => "in_progress"}
        ])
      end
    end

    it "sends the text of --description as it is" do
      Harness.with_server do |server|
        Harness.run(create_args("--description", "a \"q\" \\ Ü\r\nb"),
          env: env_for(server))

        expect(sent_description(server)).to eq("a \"q\" \\ Ü\r\nb")
      end
    end

    it "sends an empty --description as an empty string" do
      Harness.with_server do |server|
        Harness.run(create_args("--description", ""), env: env_for(server))

        expect(bodies(server)).to eq([
          {"project" => "INFRA", "title" => "T", "description" => ""}
        ])
      end
    end

    it "sends a description file as it is" do
      Harness.with_server do |server|
        text = "# Head\r\n\nÄpfel ✓ \"q\" \\\n"
        Harness.with_file("d.md", text) do |path|
          outcome = Harness.run(
            create_args("--description-file", path), env: env_for(server)
          )

          expect(outcome.to_a).to eq([0, Harness.created("INFRA"), ""])
          expect(sent_description(server)).to eq(text)
        end
      end
    end

    it "sends an empty description file as an empty string" do
      Harness.with_server do |server|
        Harness.with_file("e.md", "") do |path|
          outcome = Harness.run(
            create_args("--description-file", path), env: env_for(server)
          )

          expect(outcome.to_a).to eq([0, Harness.created("INFRA"), ""])
          expect(sent_description(server)).to eq("")
        end
      end
    end

    it "sends all of stdin for --description-file -" do
      Harness.with_server do |server|
        text = "one\ntwo Äpfel ✓\n\n```\ncode\n```\n"

        outcome = Harness.run(
          create_args("--description-file", "-"),
          env: env_for(server), stdin: text
        )

        expect(outcome.status).to eq(0)
        expect(sent_description(server)).to eq(text)
      end
    end

    it "sends an empty description for empty stdin" do
      Harness.with_server do |server|
        outcome = Harness.run(
          create_args("--description-file", "-"), env: env_for(server)
        )

        expect(outcome.status).to eq(0)
        expect(sent_description(server)).to eq("")
      end
    end

    it "reports a description file that cannot be found" do
      Harness.with_server do |server|
        path = "/nonexistent/hprb/no.md"

        outcome = Harness.run(
          create_args("--description-file", path), env: env_for(server)
        )

        expect([outcome.to_a, server.requests]).to eq([
          [1, "", "hprb: cannot read #{path} (Errno::ENOENT)\n"], []
        ])
      end
    end

    it "reports a description file that is a directory" do
      Harness.with_server do |server|
        Dir.mktmpdir("hprb-spec") do |dir|
          outcome = Harness.run(
            create_args("--description-file", dir), env: env_for(server)
          )

          expect([outcome.to_a, server.requests]).to eq([
            [1, "", "hprb: cannot read #{dir} (Errno::EISDIR)\n"], []
          ])
        end
      end
    end

    it "asks for a login before it reads a missing description file" do
      Harness.with_server do |server|
        env = {"HOME" => "/nonexistent", "HPRB_URL" => Harness.url_of(server)}

        outcome = Harness.run(
          create_args("--description-file", "/nonexistent/no.md"), env:
        )

        expect([outcome.to_a, server.requests]).to eq(
          [[1, "", "hprb: not logged in; run hprb login\n"], []]
        )
      end
    end

    it "asks for a login before it reads stdin" do
      Harness.with_server do |server|
        env = {"HOME" => "/nonexistent", "HPRB_URL" => Harness.url_of(server)}
        stdin = StringIO.new("never read")
        err = StringIO.new

        status = Hprb::CLI.new(env, stdin, StringIO.new, err)
          .run(create_args("--description-file", "-"))

        expect([status, err.string, stdin.pos]).to eq(
          [1, "hprb: not logged in; run hprb login\n", 0]
        )
      end
    end

    it "exits 2 and sends nothing for both description flags" do
      Harness.with_server do |server|
        argv = create_args("--description", "x", "--description-file", "-")

        outcome = Harness.run(argv, env: env_for(server))

        expect([outcome.to_a, server.requests]).to eq([[
          2, "", "hprb: --description and --description-file cannot be " \
            "used together\n"
        ], []])
      end
    end

    [
      ["no project", ["issue", "create", "--title", "T"]],
      ["no title", ["issue", "create", "--project", "INFRA"]],
      ["an empty project",
        ["issue", "create", "--project", "", "--title", "T"]],
      ["an empty title",
        ["issue", "create", "--project", "INFRA", "--title", ""]],
      ["no flags", ["issue", "create"]]
    ].each do |name, argv|
      it "exits 2 with the usage for #{name}" do
        Harness.with_server do |server|
          outcome = Harness.run(argv, env: env_for(server))

          expect([outcome.to_a, server.requests]).to eq(
            [[2, "", usage], []]
          )
        end
      end
    end

    it "exits 2 for a flag without a value" do
      Harness.with_server do |server|
        argv = ["issue", "create", "--project", "INFRA", "--title"]

        outcome = Harness.run(argv, env: env_for(server))

        expect([outcome.to_a, server.requests]).to eq(
          [[2, "", "hprb: missing argument: --title\n"], []]
        )
      end
    end

    it "exits 2 for an unknown flag" do
      Harness.with_server do |server|
        outcome = Harness.run(
          ["issue", "create", "--nope"], env: env_for(server)
        )

        expect([outcome.to_a, server.requests]).to eq(
          [[2, "", "hprb: invalid option: --nope\n"], []]
        )
      end
    end

    it "exits 2 for an extra word" do
      Harness.with_server do |server|
        outcome = Harness.run(create_args("extra"), env: env_for(server))

        expect([outcome.to_a, server.requests]).to eq(
          [[2, "", "hprb: unexpected argument: extra\n"], []]
        )
      end
    end

    it "prints each validation message on its own line" do
      Harness.with_server do |server|
        argv = ["issue", "create", "--project", "INFRA", "--title", " ",
          "--status", "bogus"]

        outcome = Harness.run(argv, env: env_for(server))

        expect([outcome.to_a, server.requests.size]).to eq([[
          1, "", "hprb: Title can't be blank\n" \
            "hprb: Status is not included in the list\n"
        ], 1])
      end
    end

    it "reports an unknown project from the server" do
      Harness.with_server do |server|
        outcome = Harness.run(
          ["issue", "create", "--project", "NOPE", "--title", "T"],
          env: env_for(server)
        )

        expect([outcome.to_a, server.requests.size]).to eq(
          [[1, "", "hprb: Project not found (HTTP 404)\n"], 1]
        )
      end
    end

    it "reports a bad token from the server" do
      Harness.with_server do |server|
        outcome = Harness.run(create_args, env: env_for(server, "bad"))

        expect([outcome.to_a, server.requests.size]).to eq(
          [[1, "", "hprb: Token is missing or invalid (HTTP 401)\n"], 1]
        )
      end
    end

    it "refuses a description that is not UTF-8 and sends nothing" do
      Harness.with_server do |server|
        Harness.with_file("b.md", "\xff\xfe bad") do |path|
          outcome = Harness.run(
            create_args("--description-file", path), env: env_for(server)
          )

          expect([outcome.to_a, server.requests]).to eq(
            [[1, "", "hprb: description is not valid UTF-8\n"], []]
          )
        end
      end
    end

    it "refuses a title that is not UTF-8 and sends nothing" do
      Harness.with_server do |server|
        argv = ["issue", "create", "--project", "INFRA",
          "--title", "bad \xff".b]

        outcome = Harness.run(argv, env: env_for(server))

        expect([outcome.to_a, server.requests]).to eq(
          [[1, "", "hprb: title is not valid UTF-8\n"], []]
        )
      end
    end

    it "refuses a project that is not UTF-8 and sends nothing" do
      Harness.with_server do |server|
        argv = ["issue", "create", "--project", "\xff".b, "--title", "T"]

        outcome = Harness.run(argv, env: env_for(server))

        expect([outcome.to_a, server.requests]).to eq(
          [[1, "", "hprb: project is not valid UTF-8\n"], []]
        )
      end
    end

    it "refuses a status that is not UTF-8 and sends nothing" do
      Harness.with_server do |server|
        argv = create_args("--status", "\xff".b)

        outcome = Harness.run(argv, env: env_for(server))

        expect([outcome.to_a, server.requests]).to eq(
          [[1, "", "hprb: status is not valid UTF-8\n"], []]
        )
      end
    end

    it "sends non-ASCII text that is tagged as binary" do
      Harness.with_server do |server|
        title = "Fix Äpfel ✓".b

        outcome = Harness.run(
          ["issue", "create", "--project", "INFRA", "--title", title],
          env: env_for(server)
        )

        expect([outcome.to_a, bodies(server)]).to eq([
          [0, Harness.created("INFRA"), ""],
          [{"project" => "INFRA", "title" => "Fix Äpfel ✓"}]
        ])
      end
    end

    it "reports a reply that has the wrong shape" do
      Harness.with_server do |server|
        url = Harness.url_of(server)

        outcome = Harness.run(
          create_args, env: env_for(server, "bad-shape-token")
        )

        expect(outcome.to_a).to eq(
          [1, "", "hprb: unexpected response from #{url}\n"]
        )
      end
    end
  end

  describe "update" do
    def update_args(*extra)
      ["issue", "update", "INFRA-1", *extra]
    end

    def bodies(server)
      server.requests.map { |request| JSON.parse(request[:body]) }
    end

    def usage
      "#{Hprb::Help.usage("issue update")}\n"
    end

    def json_issue(**changes)
      issue = Parity::StubServer::ISSUE.merge(changes.transform_keys(&:to_s))
      JSON.generate({"issue" => issue})
    end

    it "sends one PATCH with the four keys in a fixed order" do
      Harness.with_server do |server|
        argv = update_args(
          "--description", "D", "--pr-url", "https://x.y/1",
          "--status", "done", "--title", "T"
        )

        outcome = Harness.run(argv, env: env_for(server))

        record = server.requests.first
        expect([outcome.to_a, server.requests.size]).to eq(
          [[0, "#{updated}Parent: INFRA-9\nLabels: A, B, C\n", ""], 1]
        )
        expect(record.except(:headers)).to eq({
          verb: "PATCH", path: "/api/issues/INFRA-1",
          body: "{\"title\":\"T\",\"status\":\"done\"," \
            "\"pr_url\":\"https://x.y/1\",\"description\":\"D\"}"
        })
        expect(record[:headers].except("content-length")).to eq(
          {"authorization" => "Bearer good-token",
           "accept" => "application/json",
           "content-type" => "application/json"}
        )
      end
    end

    it "sends only the title when it is the only flag" do
      Harness.with_server do |server|
        outcome = Harness.run(
          update_args("--title", "T"), env: env_for(server)
        )

        expect(outcome.status).to eq(0)
        expect(bodies(server)).to eq([{"title" => "T"}])
      end
    end

    it "sends only the status when it is the only flag" do
      Harness.with_server do |server|
        outcome = Harness.run(
          update_args("--status", "done"), env: env_for(server)
        )

        expect(outcome.status).to eq(0)
        expect(bodies(server)).to eq([{"status" => "done"}])
      end
    end

    it "sends only the pr_url when it is the only flag" do
      Harness.with_server do |server|
        outcome = Harness.run(
          update_args("--pr-url", "https://x.y"), env: env_for(server)
        )

        expect(outcome.status).to eq(0)
        expect(bodies(server)).to eq([{"pr_url" => "https://x.y"}])
      end
    end

    it "sends only the description when it is the only flag" do
      Harness.with_server do |server|
        outcome = Harness.run(
          update_args("--description", "D"), env: env_for(server)
        )

        expect(outcome.status).to eq(0)
        expect(bodies(server)).to eq([{"description" => "D"}])
      end
    end

    it "sends an empty --pr-url and an empty --description" do
      Harness.with_server do |server|
        outcome = Harness.run(
          update_args("--pr-url", "", "--description", ""),
          env: env_for(server)
        )

        expect(outcome.status).to eq(0)
        expect(bodies(server)).to eq([{"pr_url" => "", "description" => ""}])
      end
    end

    it "sends a description file as it is" do
      Harness.with_server do |server|
        text = "# Head\r\n\nÄpfel ✓ \"q\" \\\n"
        Harness.with_file("d.md", text) do |path|
          outcome = Harness.run(
            update_args("--description-file", path), env: env_for(server)
          )

          expect(outcome.status).to eq(0)
          expect(bodies(server)).to eq([{"description" => text}])
        end
      end
    end

    it "sends all of stdin as the description" do
      Harness.with_server do |server|
        text = "# Head\r\n\nÄpfel ✓ \"q\" \\\n"

        outcome = Harness.run(
          update_args("--description-file", "-"),
          env: env_for(server), stdin: text
        )

        expect(outcome.status).to eq(0)
        expect(bodies(server)).to eq([{"description" => text}])
      end
    end

    it "reports a description file that cannot be read" do
      Harness.with_server do |server|
        path = "/nonexistent/hprb/no.md"

        outcome = Harness.run(
          update_args("--description-file", path), env: env_for(server)
        )

        expect([outcome.to_a, server.requests]).to eq([[
          1, "", "hprb: cannot read #{path} (Errno::ENOENT)\n"
        ], []])
      end
    end

    it "refuses a description that is not UTF-8 and sends nothing" do
      Harness.with_server do |server|
        Harness.with_file("b.md", "\xff\xfe bad") do |path|
          outcome = Harness.run(
            update_args("--description-file", path), env: env_for(server)
          )

          expect([outcome.to_a, server.requests]).to eq(
            [[1, "", "hprb: description is not valid UTF-8\n"], []]
          )
        end
      end
    end

    it "prints the message for a blank title and exits 1" do
      Harness.with_server do |server|
        outcome = Harness.run(
          update_args("--title", ""), env: env_for(server)
        )

        expect(outcome.to_a).to eq(
          [1, "", "hprb: Title can't be blank\n"]
        )
        expect(bodies(server)).to eq([{"title" => ""}])
      end
    end

    it "prints the message for a bad status and exits 1" do
      Harness.with_server do |server|
        outcome = Harness.run(
          update_args("--status", "bogus"), env: env_for(server)
        )

        expect(outcome.to_a).to eq(
          [1, "", "hprb: Status is not included in the list\n"]
        )
        expect(bodies(server)).to eq([{"status" => "bogus"}])
      end
    end

    it "reports a missing issue from the server's message" do
      Harness.with_server do |server|
        outcome = Harness.run(
          ["issue", "update", "NOPE-9", "--title", "T"],
          env: env_for(server)
        )

        expect([outcome.to_a, server.requests.size]).to eq(
          [[1, "", "hprb: Issue not found (HTTP 404)\n"], 1]
        )
      end
    end

    it "prints the issue as JSON with --json before the command" do
      Harness.with_server do |server|
        argv = ["--json", *update_args("--title", "T")]

        outcome = Harness.run(argv, env: env_for(server))

        expect(outcome.to_a).to eq([0, "#{json_issue(title: "T")}\n", ""])
      end
    end

    it "prints the issue as JSON with --json last" do
      Harness.with_server do |server|
        argv = [*update_args("--title", "T"), "--json"]

        outcome = Harness.run(argv, env: env_for(server))

        expect(outcome.to_a).to eq([0, "#{json_issue(title: "T")}\n", ""])
      end
    end

    it "prints a cleared pr_url as null" do
      Harness.with_server do |server|
        outcome = Harness.run(
          update_args("--pr-url", "", "--json"), env: env_for(server)
        )

        expect(outcome.to_a).to eq(
          [0, "#{json_issue(pr_url: nil)}\n", ""]
        )
      end
    end

    it "sends non-ASCII text as bytes with a byte-accurate length" do
      Harness.with_server do |server|
        outcome = Harness.run(
          update_args("--title", "tïtle ✓"), env: env_for(server)
        )

        record = server.requests.first
        expect(outcome.status).to eq(0)
        expect(record[:body].b).to eq("{\"title\":\"tïtle ✓\"}".b)
        expect(record[:headers]["content-length"])
          .to eq("{\"title\":\"tïtle ✓\"}".bytesize.to_s)
        expect(record[:path]).to eq("/api/issues/INFRA-1")
      end
    end

    it "encodes an identifier that has a space" do
      Harness.with_server do |server|
        outcome = Harness.run(
          ["issue", "update", "In-fra x-3", "--title", "T"],
          env: env_for(server)
        )

        expect(outcome.status).to eq(0)
        expect(server.requests.map { |request| request[:path] }).to eq(
          ["/api/issues/In-fra%20x-3"]
        )
      end
    end

    it "encodes an identifier that has a slash" do
      Harness.with_server do |server|
        outcome = Harness.run(
          ["issue", "update", "a/b-1", "--title", "T"],
          env: env_for(server)
        )

        expect(outcome.status).to eq(0)
        expect(server.requests.map { |request| request[:path] }).to eq(
          ["/api/issues/a%2Fb-1"]
        )
      end
    end

    it "exits 2 with the reason and the usage when nothing changes" do
      Harness.with_server do |server|
        outcome = Harness.run(update_args, env: env_for(server))

        expect([outcome.to_a, server.requests]).to eq(
          [[2, "", "hprb: nothing to update\n#{usage}"], []]
        )
      end
    end

    it "does not count --json as a change" do
      Harness.with_server do |server|
        outcome = Harness.run(update_args("--json"), env: env_for(server))

        expect([outcome.to_a, server.requests]).to eq(
          [[2, "", "hprb: nothing to update\n#{usage}"], []]
        )
      end
    end

    it "exits 2 and sends nothing for both description flags" do
      Harness.with_server do |server|
        argv = update_args("--description", "x", "--description-file", "-")

        outcome = Harness.run(argv, env: env_for(server))

        expect([outcome.to_a, server.requests]).to eq([[
          2, "", "hprb: --description and --description-file cannot be " \
            "used together\n"
        ], []])
      end
    end

    it "exits 2 and sends nothing for a missing identifier" do
      Harness.with_server do |server|
        outcome = Harness.run(["issue", "update"], env: env_for(server))

        expect([outcome.to_a, server.requests]).to eq(
          [[2, "", "hprb: #{usage}"], []]
        )
      end
    end

    it "exits 2 and sends nothing when a flag takes the identifier's place" do
      Harness.with_server do |server|
        outcome = Harness.run(
          ["issue", "update", "--title", "T"], env: env_for(server)
        )

        expect([outcome.to_a, server.requests]).to eq(
          [[2, "", "hprb: #{usage}"], []]
        )
      end
    end

    it "exits 2 and sends nothing for an extra identifier" do
      Harness.with_server do |server|
        outcome = Harness.run(
          update_args("--title", "T", "OTHER-2"), env: env_for(server)
        )

        expect([outcome.to_a, server.requests]).to eq(
          [[2, "", "hprb: unexpected argument: OTHER-2\n"], []]
        )
      end
    end

    it "reports a usage error before it asks for a login" do
      Harness.with_server do |server|
        env = {"HOME" => "/nonexistent", "HPRB_URL" => Harness.url_of(server)}

        outcome = Harness.run(update_args, env:)

        expect([outcome.to_a, server.requests]).to eq(
          [[2, "", "hprb: nothing to update\n#{usage}"], []]
        )
      end
    end

    it "asks for a login when the usage is right" do
      Harness.with_server do |server|
        env = {"HOME" => "/nonexistent", "HPRB_URL" => Harness.url_of(server)}

        outcome = Harness.run(update_args("--title", "T"), env:)

        expect([outcome.to_a, server.requests]).to eq(
          [[1, "", "hprb: not logged in; run hprb login\n"], []]
        )
      end
    end

    it "reports a reply that has the wrong shape" do
      Harness.with_server do |server|
        url = Harness.url_of(server)

        outcome = Harness.run(
          update_args("--title", "T"), env: env_for(server, "bad-shape-token")
        )

        expect(outcome.to_a).to eq(
          [1, "", "hprb: unexpected response from #{url}\n"]
        )
      end
    end
  end

  describe "list" do
    def list_json
      issues = Parity::StubServer::LIST_ISSUES.map do |issue|
        issue.slice(*Hprb::IssueView::TEXT_KEYS, "url")
      end
      "#{JSON.generate({"issues" => issues})}\n"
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
          [{verb: "GET", path: "/api/issues",
            headers: {"authorization" => "Bearer good-token",
                      "accept" => "application/json"},
            body: ""}]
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

    it "prints an empty issues array as JSON for an empty list" do
      Harness.with_server do |server|
        env = env_for(server, "empty-list-token")

        outcome = Harness.run(["issue", "list", "--json"], env:)

        expect([outcome.to_a, server.requests.size]).to eq(
          [[0, "{\"issues\":[]}\n", ""], 1]
        )
      end
    end

    it "prints No issues. when a search or a label matches nothing" do
      Harness.with_server do |server|
        env = env_for(server, "empty-list-token")

        outcomes = [["--search", "x"], ["--label", "X"]].map do |args|
          Harness.run(["issue", "list", *args], env:).to_a
        end

        expect([outcomes, paths(server)]).to eq([
          [[0, "No issues.\n", ""]] * 2,
          ["/api/issues?search=x", "/api/issues?labels%5B%5D=X"]
        ])
      end
    end

    it "prints the list lines under --search, blank or not" do
      Harness.with_server do |server|
        env = env_for(server)
        lines = "INFRA-12  in_progress  Rotate Äpfel\n" \
          "HP-3      backlog      Bare\n" \
          "Ü-1       done         Closed\n"

        outcomes = [["x"], [""]].map do |args|
          Harness.run(["issue", "list", "--search", *args], env:).to_a
        end

        expect(outcomes).to eq([[0, lines, ""]] * 2)
        expect(paths(server)).to eq(
          ["/api/issues?search=x", "/api/issues?search="]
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
            "\"description\":\"One\\nTwo\\n\\n- Three\"," \
            "\"url\":\"https://app.example.test/issues/INFRA-1\"}]}\n", ""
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
          ["issue", "list", "--all", "--project", "a/b&c=d"],
          ["issue", "list", "--search", "café & 50%"],
          ["issue", "list", "--search", ""],
          ["issue", "list", "--search", "x", "--all", "--project", "INFRA"],
          ["issue", "list", "--search", "x", "--status", "done", "--json"],
          ["issue", "list", "--label", "X"],
          ["issue", "list", "--label", "Y", "--label", "X"],
          ["issue", "list", "--label", "a, b", "--label", "  bUg "],
          ["issue", "list", "--label", ""],
          ["issue", "list", "--label", "x", "--search", "y", "--all",
            "--project", "INFRA"]
        ]

        statuses = argvs.map { |argv| Harness.run(argv, env:).status }

        expect(statuses).to eq([0] * 14)
        expect(paths(server)).to eq([
          "/api/issues?project=INFRA",
          "/api/issues?status=done",
          "/api/issues?all=true",
          "/api/issues?project=In-fra+x&status=ready%2Cin_review",
          "/api/issues?project=a%2Fb%26c%3Dd&all=true",
          "/api/issues?search=caf%C3%A9+%26+50%25",
          "/api/issues?search=",
          "/api/issues?project=INFRA&all=true&search=x",
          "/api/issues?status=done&search=x",
          "/api/issues?labels%5B%5D=X",
          "/api/issues?labels%5B%5D=Y&labels%5B%5D=X",
          "/api/issues?labels%5B%5D=a%2C+b&labels%5B%5D=++bUg+",
          "/api/issues?labels%5B%5D=",
          "/api/issues?project=INFRA&all=true&search=y&labels%5B%5D=x"
        ])
      end
    end

    it "exits 2 and sends nothing for a usage error" do
      Harness.with_server do |server|
        env = env_for(server)

        outcomes = [
          ["--all", "--status", "done"], ["extra"], ["--status"],
          ["--project"], ["--nope"], ["--search"], ["--label"]
        ].map { |args| Harness.run(["issue", "list", *args], env:).to_a }

        expect(outcomes).to eq([
          [2, "", "hprb: --all and --status cannot be used together\n"],
          [2, "", "hprb: unexpected argument: extra\n"],
          [2, "", "hprb: missing argument: --status\n"],
          [2, "", "hprb: missing argument: --project\n"],
          [2, "", "hprb: invalid option: --nope\n"],
          [2, "", "hprb: missing argument: --search\n"],
          [2, "", "hprb: missing argument: --label\n"]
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

    it "reports the server's message for a bad label name" do
      Harness.with_server do |server|
        env = env_for(server)

        outcome = Harness.run(["issue", "list", "--label", "nope"], env:)

        expect(outcome.to_a).to eq([
          1, "", "hprb: Unknown Label: nope (HTTP 422)\n"
        ])
        expect(server.requests.size).to eq(1)
      end
    end

    it "lists the same lines for a label as for no filter" do
      Harness.with_server do |server|
        env = env_for(server)

        plain = Harness.run(["issue", "list"], env:)
        labelled = Harness.run(["issue", "list", "--label", "X"], env:)
        plain_json = Harness.run(["--json", "issue", "list"], env:)
        labelled_json = Harness.run(
          ["--json", "issue", "list", "--label", "X"], env:
        )

        expect(labelled.to_a).to eq(plain.to_a)
        expect(labelled_json.to_a).to eq(plain_json.to_a)
        expect(plain.stdout).to include("INFRA-12")
        expect(labelled_json.stdout).not_to include("\"labels\"")
      end
    end

    it "lists the label flag in the help text" do
      outcome = Harness.run(["issue", "list", "--help"])

      expect(outcome.stdout)
        .to match(/^  --label NAME +Show only the issues with this label/)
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

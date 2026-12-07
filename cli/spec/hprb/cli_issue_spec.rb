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
    "\"description\":\"One\\nTwo\\n\\n- Three\"}}\n"
  end

  it "prints the heading, status, PR and description" do
    Harness.with_server do |server|
      outcome = Harness.run(["issue", "view", "INFRA-1"], env: env_for(server))

      expect([outcome.to_a, server.requests]).to eq([
        [0, "INFRA-1  Fix Äpfel ✓\nStatus: in_progress\n" \
          "PR: https://github.com/o/r/pull/1\n\nOne\nTwo\n\n- Three\n", ""],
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
        "commands: create, list, view\n"
    ])
  end

  it "exits 2 for an unknown subcommand" do
    outcome = Harness.run(["issue", "frob"])

    expect(outcome.to_a).to eq([
      2, "", "hprb: unknown issue command: frob\n" \
        "usage: hprb issue <command> [options]\n" \
        "commands: create, list, view\n"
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
        "project_key" => "INFRA", "pr_url" => nil, "description" => ""
      }})
    end

    def usage
      "hprb: usage: hprb issue create --project KEY --title " \
        "TITLE [--status KEY]\n  [--description TEXT | " \
        "--description-file PATH]\n"
    end

    it "posts a JSON body and prints only the identifier" do
      Harness.with_server do |server|
        outcome = Harness.run(create_args, env: env_for(server))

        body = "{\"project\":\"INFRA\",\"title\":\"T\"}"
        expect([outcome.to_a, requests(server)]).to eq(
          [[0, "INFRA-42\n", ""], [post_record(body)]]
        )
      end
    end

    it "prints the identifier of the project it was given" do
      Harness.with_server do |server|
        argv = ["issue", "create", "--project", "HP", "--title", "T"]

        outcome = Harness.run(argv, env: env_for(server))

        expect(outcome.to_a).to eq([0, "HP-42\n", ""])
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

          expect(outcome.to_a).to eq([0, "INFRA-42\n", ""])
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

          expect(outcome.to_a).to eq([0, "INFRA-42\n", ""])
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
          [0, "INFRA-42\n", ""],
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
            "\"description\":\"One\\nTwo\\n\\n- Three\"}]}\n", ""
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

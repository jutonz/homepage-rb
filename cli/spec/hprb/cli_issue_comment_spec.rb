require_relative "../support/harness"

RSpec.describe Hprb::CLI, "issue comment" do
  def posted(text)
    ["POST", "/api/issues/INFRA-1/comments",
      JSON.generate({"comment" => {"body" => text}})]
  end

  def comment_json(text)
    "{\"comment\":{\"id\":3,\"body\":#{JSON.generate(text)}," \
      "\"created_at\":\"2026-12-02T10:00:00.000Z\"," \
      "\"updated_at\":\"2026-12-02T10:00:00.000Z\",\"via\":\"agent\"}}\n"
  end

  def patched(id, text)
    ["PATCH", "/api/issues/INFRA-1/comments/#{id}",
      JSON.generate({"comment" => {"body" => text}})]
  end

  def edited_json(id, text)
    "{\"comment\":{\"id\":#{id},\"body\":#{JSON.generate(text)}," \
      "\"created_at\":\"2026-12-0#{id}T10:00:00.000Z\"," \
      "\"updated_at\":\"2026-12-03T10:00:00.000Z\",\"via\":" \
      "#{(id == 2) ? "\"agent\"" : "null"}}}\n"
  end

  def edit_usage
    "hprb: usage: hprb issue comment edit IDENTIFIER COMMENT_ID " \
      "--body-file PATH\n"
  end

  def deleted_json(id)
    fields = if id == 2
      ["\"Äpfel ✓\"", "10", "\"agent\""]
    else
      ["\"First\\nline two\"", "11", "null"]
    end
    "{\"comment\":{\"id\":#{id},\"body\":#{fields[0]}," \
      "\"created_at\":\"2026-12-0#{id}T10:00:00.000Z\"," \
      "\"updated_at\":\"2026-12-0#{id}T#{fields[1]}:00:00.000Z\"," \
      "\"via\":#{fields[2]}}}\n"
  end

  def delete_usage
    "hprb: usage: hprb issue comment delete IDENTIFIER COMMENT_ID\n"
  end

  def add_usage
    "hprb: usage: hprb issue comment add IDENTIFIER --body-file PATH\n"
  end

  describe "add" do
    it "sends the text of the file and prints nothing" do
      Harness.with_server do |server|
        text = "# Head\r\n\nÄpfel ✓ \"q\" \\\n"
        Harness.with_file("c.md", text) do |path|
          argv = ["issue", "comment", "add", "INFRA-1", "--body-file", path]

          outcome = Harness.run(argv, env: Harness.env_for(server))

          expect([outcome.to_a, Harness.sent_requests(server)]).to eq(
            [[0, "", ""], [posted(text)]]
          )
        end
      end
    end

    it "sends all of stdin for --body-file -" do
      Harness.with_server do |server|
        argv = ["issue", "comment", "add", "INFRA-1", "--body-file", "-"]

        outcome = Harness.run(
          argv, env: Harness.env_for(server), stdin: "from\nstdin Ä\n"
        )

        expect([outcome.to_a, Harness.sent_requests(server)]).to eq(
          [[0, "", ""], [posted("from\nstdin Ä\n")]]
        )
      end
    end

    it "prints the new comment as JSON in each position" do
      Harness.with_server do |server|
        env = Harness.env_for(server)
        tail = ["issue", "comment", "add", "INFRA-1", "--body-file", "-"]

        outcomes = [
          ["--json", *tail], [*tail, "--json"],
          ["issue", "comment", "add", "--json", "INFRA-1", "--body-file", "-"]
        ].map { |argv| Harness.run(argv, env:, stdin: "Äpfel").to_a }

        expect(outcomes).to eq([[0, comment_json("Äpfel"), ""]] * 3)
      end
    end

    it "sends the identifier as one encoded path segment" do
      Harness.with_server do |server|
        argv = ["issue", "comment", "add", "a/b-1", "--body-file", "-"]

        Harness.run(argv, env: Harness.env_for(server), stdin: "x")

        paths = Harness.sent_requests(server).map { |request| request[1] }
        expect(paths).to eq(["/api/issues/a%2Fb-1/comments"])
      end
    end

    it "prints the message of an empty body and exits 1" do
      Harness.with_server do |server|
        argv = ["issue", "comment", "add", "INFRA-1", "--body-file", "-"]

        outcome = Harness.run(argv, env: Harness.env_for(server), stdin: " \n")

        expect([outcome.to_a, server.requests.size]).to eq(
          [[1, "", "hprb: Body can't be blank\n"], 1]
        )
      end
    end

    it "reports an unknown issue from the server's message" do
      Harness.with_server do |server|
        argv = ["issue", "comment", "add", "NOPE-9", "--body-file", "-"]

        outcome = Harness.run(argv, env: Harness.env_for(server), stdin: "x")

        expect([outcome.to_a, server.requests.size]).to eq(
          [[1, "", "hprb: Issue not found (HTTP 404)\n"], 1]
        )
      end
    end

    it "exits 2 and sends nothing without an identifier or a file" do
      Harness.with_server do |server|
        env = Harness.env_for(server)

        outcomes = [
          ["issue", "comment", "add"],
          ["issue", "comment", "add", "INFRA-1"],
          ["issue", "comment", "add", "INFRA-1", "--json"],
          ["issue", "comment", "add", "--body-file", "-"],
          ["issue", "comment", "add", "", "--body-file", "-"]
        ].map { |argv| Harness.run(argv, env:, stdin: "x").to_a }

        expect(outcomes).to eq([[2, "", add_usage]] * 5)
        expect(server.requests).to eq([])
      end
    end

    it "exits 2 and sends nothing for a second identifier" do
      Harness.with_server do |server|
        argv = ["issue", "comment", "add", "INFRA-1", "INFRA-2",
          "--body-file", "-"]

        outcome = Harness.run(argv, env: Harness.env_for(server), stdin: "x")

        expect([outcome.to_a, server.requests]).to eq(
          [[2, "", "hprb: unexpected argument: INFRA-2\n"], []]
        )
      end
    end

    it "asks for a login and reads no stdin without a token" do
      Harness.with_server do |server|
        env = {"HOME" => "/nonexistent", "HPRB_URL" => Harness.url_of(server)}
        stdin = StringIO.new("never read")
        err = StringIO.new

        status = Hprb::CLI.new(env, stdin, StringIO.new, err)
          .run(["issue", "comment", "add", "INFRA-1", "--body-file", "-"])

        expect([status, err.string, stdin.pos, server.requests]).to eq(
          [1, "hprb: not logged in; run hprb login\n", 0, []]
        )
      end
    end

    it "reports a file that cannot be read and sends nothing" do
      Harness.with_server do |server|
        path = "/nonexistent/hprb/c.md"
        argv = ["issue", "comment", "add", "INFRA-1", "--body-file", path]

        outcome = Harness.run(argv, env: Harness.env_for(server))

        expect([outcome.to_a, server.requests]).to eq([
          [1, "", "hprb: cannot read #{path} (Errno::ENOENT)\n"], []
        ])
      end
    end

    it "refuses a body that is not UTF-8 and sends nothing" do
      Harness.with_server do |server|
        Harness.with_file("b.md", "\xff\xfe bad") do |path|
          argv = ["issue", "comment", "add", "INFRA-1", "--body-file", path]

          outcome = Harness.run(argv, env: Harness.env_for(server))

          expect([outcome.to_a, server.requests]).to eq(
            [[1, "", "hprb: body is not valid UTF-8\n"], []]
          )
        end
      end
    end

    it "reports a reply that has the wrong shape" do
      Harness.with_server do |server|
        url = Harness.url_of(server)
        argv = ["issue", "comment", "add", "INFRA-1", "--body-file", "-"]

        outcome = Harness.run(
          argv, env: Harness.env_for(server, "bad-shape-token"), stdin: "x"
        )

        expect([outcome.to_a, server.requests.size]).to eq(
          [[1, "", "hprb: unexpected response from #{url}\n"], 1]
        )
      end
    end
  end

  describe "edit" do
    it "sends the text of the file and prints nothing" do
      Harness.with_server do |server|
        text = "# Head\r\n\nÄpfel ✓ \"q\" \\\n"
        Harness.with_file("c.md", text) do |path|
          argv = ["issue", "comment", "edit", "INFRA-1", "2",
            "--body-file", path]

          outcome = Harness.run(argv, env: Harness.env_for(server))

          expect([outcome.to_a, Harness.sent_requests(server)]).to eq(
            [[0, "", ""], [patched(2, text)]]
          )
        end
      end
    end

    it "sends all of stdin for --body-file - in either position" do
      Harness.with_server do |server|
        env = Harness.env_for(server)
        stdin = "from\nstdin Ä\n"

        outcomes = [
          ["issue", "comment", "edit", "--body-file", "-", "INFRA-1", "1"],
          ["issue", "comment", "edit", "INFRA-1", "1", "--body-file", "-"]
        ].map { |argv| Harness.run(argv, env:, stdin:).to_a }

        expect([outcomes, Harness.sent_requests(server)]).to eq(
          [[[0, "", ""]] * 2, [patched(1, stdin)] * 2]
        )
      end
    end

    it "prints the edited comment as JSON in each position" do
      Harness.with_server do |server|
        env = Harness.env_for(server)

        outcomes = [
          ["--json", "issue", "comment", "edit", "INFRA-1", "2",
            "--body-file", "-"],
          ["issue", "comment", "edit", "--json", "INFRA-1", "2",
            "--body-file", "-"],
          ["issue", "comment", "edit", "INFRA-1", "2", "--body-file", "-",
            "--json"]
        ].map { |argv| Harness.run(argv, env:, stdin: "Äpfel").to_a }

        expect(outcomes).to eq([[0, edited_json(2, "Äpfel"), ""]] * 3)
      end
    end

    it "prints a null via as JSON null" do
      Harness.with_server do |server|
        argv = ["issue", "comment", "edit", "INFRA-1", "1",
          "--body-file", "-", "--json"]

        outcome = Harness.run(argv, env: Harness.env_for(server), stdin: "x")

        expect(outcome.to_a).to eq([0, edited_json(1, "x"), ""])
      end
    end

    it "sends the identifier and the comment id as encoded segments" do
      Harness.with_server do |server|
        env = Harness.env_for(server)

        outcomes = [
          ["issue", "comment", "edit", "INFRA-1", "1/2", "--body-file", "-"],
          ["issue", "comment", "edit", "a/b-1", "1", "--body-file", "-"]
        ].map { |argv| Harness.run(argv, env:, stdin: "x").to_a }

        paths = Harness.sent_requests(server).map { |request| request[1] }
        expect([outcomes.map(&:first), paths]).to eq([
          [1, 1],
          ["/api/issues/INFRA-1/comments/1%2F2",
            "/api/issues/a%2Fb-1/comments/1"]
        ])
      end
    end

    it "prints the message of an unknown comment and exits 1" do
      Harness.with_server do |server|
        argv = ["issue", "comment", "edit", "INFRA-1", "9",
          "--body-file", "-"]

        outcome = Harness.run(argv, env: Harness.env_for(server), stdin: "x")

        expect([outcome.to_a, server.requests.size]).to eq(
          [[1, "", "hprb: Comment not found (HTTP 404)\n"], 1]
        )
      end
    end

    it "prints the message of an unknown issue and exits 1" do
      Harness.with_server do |server|
        argv = ["issue", "comment", "edit", "NOPE-9", "1",
          "--body-file", "-"]

        outcome = Harness.run(argv, env: Harness.env_for(server), stdin: "x")

        paths = Harness.sent_requests(server).map { |request| request[1] }
        expect([outcome.to_a, paths]).to eq([
          [1, "", "hprb: Issue not found (HTTP 404)\n"],
          ["/api/issues/NOPE-9/comments/1"]
        ])
      end
    end

    it "prints the message of an empty body and exits 1" do
      Harness.with_server do |server|
        argv = ["issue", "comment", "edit", "INFRA-1", "1",
          "--body-file", "-"]

        outcome = Harness.run(argv, env: Harness.env_for(server), stdin: " \n")

        expect([outcome.to_a, server.requests.size]).to eq(
          [[1, "", "hprb: Body can't be blank\n"], 1]
        )
      end
    end

    it "exits 2 and sends nothing without an argument or a file" do
      Harness.with_server do |server|
        env = Harness.env_for(server)

        outcomes = [
          ["issue", "comment", "edit"],
          ["issue", "comment", "edit", "--body-file", "-"],
          ["issue", "comment", "edit", "INFRA-1", "--body-file", "-"],
          ["issue", "comment", "edit", "INFRA-1", "1"],
          ["issue", "comment", "edit", "", "1", "--body-file", "-"],
          ["issue", "comment", "edit", "INFRA-1", "", "--body-file", "-"]
        ].map { |argv| Harness.run(argv, env:, stdin: "x").to_a }

        expect(outcomes).to eq([[2, "", edit_usage]] * 6)
        expect(server.requests).to eq([])
      end
    end

    it "exits 2 and sends nothing for an extra argument" do
      Harness.with_server do |server|
        argv = ["issue", "comment", "edit", "INFRA-1", "1", "2",
          "--body-file", "-"]

        outcome = Harness.run(argv, env: Harness.env_for(server), stdin: "x")

        expect([outcome.to_a, server.requests]).to eq(
          [[2, "", "hprb: unexpected argument: 2\n"], []]
        )
      end
    end

    it "asks for a login and sends nothing without a token" do
      Harness.with_server do |server|
        env = {"HOME" => "/nonexistent", "HPRB_URL" => Harness.url_of(server)}
        stdin = StringIO.new("never read")
        err = StringIO.new

        status = Hprb::CLI.new(env, stdin, StringIO.new, err)
          .run(["issue", "comment", "edit", "INFRA-1", "1",
            "--body-file", "-"])

        expect([status, err.string, stdin.pos, server.requests]).to eq(
          [1, "hprb: not logged in; run hprb login\n", 0, []]
        )
      end
    end

    it "reports a file that cannot be read and sends nothing" do
      Harness.with_server do |server|
        path = "/nonexistent/hprb/c.md"
        argv = ["issue", "comment", "edit", "INFRA-1", "1",
          "--body-file", path]

        outcome = Harness.run(argv, env: Harness.env_for(server))

        expect([outcome.to_a, server.requests]).to eq([
          [1, "", "hprb: cannot read #{path} (Errno::ENOENT)\n"], []
        ])
      end
    end

    it "refuses a body that is not UTF-8 and sends nothing" do
      Harness.with_server do |server|
        Harness.with_file("b.md", "\xff\xfe bad") do |path|
          argv = ["issue", "comment", "edit", "INFRA-1", "1",
            "--body-file", path]

          outcome = Harness.run(argv, env: Harness.env_for(server))

          expect([outcome.to_a, server.requests]).to eq(
            [[1, "", "hprb: body is not valid UTF-8\n"], []]
          )
        end
      end
    end

    it "reports a reply that has the wrong shape" do
      Harness.with_server do |server|
        url = Harness.url_of(server)
        argv = ["issue", "comment", "edit", "INFRA-1", "1",
          "--body-file", "-"]

        outcome = Harness.run(
          argv, env: Harness.env_for(server, "bad-shape-token"), stdin: "x"
        )

        expect([outcome.to_a, server.requests.size]).to eq(
          [[1, "", "hprb: unexpected response from #{url}\n"], 1]
        )
      end
    end
  end

  describe "delete" do
    it "sends an empty DELETE, prints nothing and exits 0" do
      Harness.with_server do |server|
        argv = ["issue", "comment", "delete", "INFRA-1", "2"]

        outcome = Harness.run(argv, env: Harness.env_for(server))

        expect([outcome.to_a, Harness.sent_requests(server)]).to eq(
          [[0, "", ""], [["DELETE", "/api/issues/INFRA-1/comments/2", ""]]]
        )
      end
    end

    it "prints the deleted comment as JSON in each position" do
      Harness.with_server do |server|
        env = Harness.env_for(server)

        outcomes = [
          ["--json", "issue", "comment", "delete", "INFRA-1", "2"],
          ["issue", "comment", "delete", "--json", "INFRA-1", "2"],
          ["issue", "comment", "delete", "INFRA-1", "2", "--json"]
        ].map { |argv| Harness.run(argv, env:).to_a }

        expect(outcomes).to eq([[0, deleted_json(2), ""]] * 3)
      end
    end

    it "prints a null via as JSON null" do
      Harness.with_server do |server|
        argv = ["issue", "comment", "delete", "INFRA-1", "1", "--json"]

        outcome = Harness.run(argv, env: Harness.env_for(server))

        expect(outcome.to_a).to eq([0, deleted_json(1), ""])
      end
    end

    it "sends the identifier and the comment id as encoded segments" do
      Harness.with_server do |server|
        env = Harness.env_for(server)

        outcomes = [
          ["issue", "comment", "delete", "INFRA-1", "1/2"],
          ["issue", "comment", "delete", "INFRA-1", "1?x%"],
          ["issue", "comment", "delete", "a/b-1", "1"]
        ].map { |argv| Harness.run(argv, env:).to_a }

        paths = Harness.sent_requests(server).map { |request| request[1] }
        expect([outcomes.map(&:first), paths]).to eq([
          [1, 1, 1],
          ["/api/issues/INFRA-1/comments/1%2F2",
            "/api/issues/INFRA-1/comments/1%3Fx%25",
            "/api/issues/a%2Fb-1/comments/1"]
        ])
      end
    end

    it "prints the message of an unknown comment and exits 1" do
      Harness.with_server do |server|
        argv = ["issue", "comment", "delete", "INFRA-1", "9"]

        outcome = Harness.run(argv, env: Harness.env_for(server))

        expect([outcome.to_a, server.requests.size]).to eq(
          [[1, "", "hprb: Comment not found (HTTP 404)\n"], 1]
        )
      end
    end

    it "prints the message of an unknown issue and exits 1" do
      Harness.with_server do |server|
        argv = ["issue", "comment", "delete", "NOPE-9", "1"]

        outcome = Harness.run(argv, env: Harness.env_for(server))

        paths = Harness.sent_requests(server).map { |request| request[1] }
        expect([outcome.to_a, paths]).to eq([
          [1, "", "hprb: Issue not found (HTTP 404)\n"],
          ["/api/issues/NOPE-9/comments/1"]
        ])
      end
    end

    it "exits 2 and sends nothing without an identifier or a comment id" do
      Harness.with_server do |server|
        env = Harness.env_for(server)

        outcomes = [
          ["issue", "comment", "delete"],
          ["issue", "comment", "delete", "INFRA-1"],
          ["issue", "comment", "delete", "", "1"],
          ["issue", "comment", "delete", "INFRA-1", ""]
        ].map { |argv| Harness.run(argv, env:).to_a }

        expect(outcomes).to eq([[2, "", delete_usage]] * 4)
        expect(server.requests).to eq([])
      end
    end

    it "exits 2 and sends nothing for an extra argument" do
      Harness.with_server do |server|
        argv = ["issue", "comment", "delete", "INFRA-1", "1", "2"]

        outcome = Harness.run(argv, env: Harness.env_for(server))

        expect([outcome.to_a, server.requests]).to eq(
          [[2, "", "hprb: unexpected argument: 2\n"], []]
        )
      end
    end

    it "deletes without reading stdin" do
      Harness.with_server do |server|
        stdin = StringIO.new("never read")
        out = StringIO.new

        status = Hprb::CLI
          .new(Harness.env_for(server), stdin, out, StringIO.new)
          .run(["issue", "comment", "delete", "INFRA-1", "1"])

        expect([status, out.string, stdin.pos, server.requests.size])
          .to eq([0, "", 0, 1])
      end
    end

    it "asks for a login and sends nothing without a token" do
      Harness.with_server do |server|
        env = {"HOME" => "/nonexistent", "HPRB_URL" => Harness.url_of(server)}
        stdin = StringIO.new("never read")
        err = StringIO.new

        status = Hprb::CLI.new(env, stdin, StringIO.new, err)
          .run(["issue", "comment", "delete", "INFRA-1", "1"])

        expect([status, err.string, stdin.pos, server.requests]).to eq(
          [1, "hprb: not logged in; run hprb login\n", 0, []]
        )
      end
    end

    it "reports a reply that has the wrong shape" do
      Harness.with_server do |server|
        url = Harness.url_of(server)
        argv = ["issue", "comment", "delete", "INFRA-1", "1"]

        outcome = Harness.run(
          argv, env: Harness.env_for(server, "bad-shape-token")
        )

        expect([outcome.to_a, server.requests.size]).to eq(
          [[1, "", "hprb: unexpected response from #{url}\n"], 1]
        )
      end
    end
  end

  describe "list" do
    it "prints each comment's date and body, with a blank line between" do
      Harness.with_server do |server|
        outcome = Harness.run(
          ["issue", "comment", "list", "INFRA-1"], env: Harness.env_for(server)
        )

        expect([outcome.to_a, Harness.sent_requests(server)]).to eq([
          [0, "#1 2026-12-01T10:00:00.000Z (edited)\nFirst\nline two\n\n" \
            "#2 2026-12-02T10:00:00.000Z via agent\nÄpfel ✓\n", ""],
          [["GET", "/api/issues/INFRA-1/comments", ""]]
        ])
      end
    end

    it "says there are no comments" do
      Harness.with_server do |server|
        outcome = Harness.run(
          ["issue", "comment", "list", "INFRA-2"], env: Harness.env_for(server)
        )

        expect(outcome.to_a).to eq([0, "No comments.\n", ""])
      end
    end

    it "prints an empty array as JSON when there are no comments" do
      Harness.with_server do |server|
        outcome = Harness.run(
          ["issue", "comment", "list", "INFRA-2", "--json"],
          env: Harness.env_for(server)
        )

        expect(outcome.to_a).to eq([0, "{\"comments\":[]}\n", ""])
      end
    end

    it "prints JSON in each position" do
      Harness.with_server do |server|
        env = Harness.env_for(server)
        json = "{\"comments\":[" \
          "{\"id\":1,\"body\":\"First\\nline two\"," \
          "\"created_at\":\"2026-12-01T10:00:00.000Z\"," \
          "\"updated_at\":\"2026-12-01T11:00:00.000Z\",\"via\":null}," \
          "{\"id\":2,\"body\":\"Äpfel ✓\"," \
          "\"created_at\":\"2026-12-02T10:00:00.000Z\"," \
          "\"updated_at\":\"2026-12-02T10:00:00.000Z\",\"via\":\"agent\"}]}\n"

        outcomes = [
          ["--json", "issue", "comment", "list", "INFRA-1"],
          ["issue", "comment", "list", "--json", "INFRA-1"],
          ["issue", "comment", "list", "INFRA-1", "--json"]
        ].map { |argv| Harness.run(argv, env:).to_a }

        expect(outcomes).to eq([[0, json, ""]] * 3)
      end
    end

    it "reports an unknown issue from the server's message" do
      Harness.with_server do |server|
        outcome = Harness.run(
          ["issue", "comment", "list", "NOPE-9"], env: Harness.env_for(server)
        )

        expect([outcome.to_a, server.requests.size]).to eq(
          [[1, "", "hprb: Issue not found (HTTP 404)\n"], 1]
        )
      end
    end

    it "exits 2 and sends nothing without an identifier" do
      Harness.with_server do |server|
        env = Harness.env_for(server)

        outcomes = [
          ["issue", "comment", "list"], ["issue", "comment", "list", ""]
        ].map { |argv| Harness.run(argv, env:).to_a }

        usage = "hprb: usage: hprb issue comment list IDENTIFIER\n"
        expect(outcomes).to eq([[2, "", usage]] * 2)
        expect(server.requests).to eq([])
      end
    end

    it "exits 2 and sends nothing for a second identifier" do
      Harness.with_server do |server|
        outcome = Harness.run(
          ["issue", "comment", "list", "INFRA-1", "INFRA-2"],
          env: Harness.env_for(server)
        )

        expect([outcome.to_a, server.requests]).to eq(
          [[2, "", "hprb: unexpected argument: INFRA-2\n"], []]
        )
      end
    end

    it "asks for a login and sends nothing when there is no token" do
      Harness.with_server do |server|
        env = Harness.env_for(server).except("HPRB_API_TOKEN")

        outcome = Harness.run(["issue", "comment", "list", "INFRA-1"], env:)

        expect([outcome.to_a, server.requests]).to eq(
          [[1, "", "hprb: not logged in; run hprb login\n"], []]
        )
      end
    end

    it "reports a reply that has the wrong shape" do
      Harness.with_server do |server|
        url = Harness.url_of(server)

        outcome = Harness.run(
          ["issue", "comment", "list", "INFRA-1"],
          env: Harness.env_for(server, "bad-shape-token")
        )

        expect(outcome.to_a).to eq(
          [1, "", "hprb: unexpected response from #{url}\n"]
        )
      end
    end
  end

  it "prints the comment usage and exits 2 with no subcommand" do
    outcome = Harness.run(["issue", "comment"])

    expect(outcome.to_a).to eq([
      2, "", "hprb: usage: hprb issue comment <command> [options]\n" \
        "commands: add, delete, edit, list\n"
    ])
  end

  it "exits 2 for an unknown subcommand" do
    outcome = Harness.run(["issue", "comment", "frob"])

    expect(outcome.to_a).to eq([
      2, "", "hprb: unknown issue comment command: frob\n" \
        "usage: hprb issue comment <command> [options]\n" \
        "commands: add, delete, edit, list\n"
    ])
  end
end

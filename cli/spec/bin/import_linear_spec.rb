require "json"
require "timeout"
require "tmpdir"
require_relative "../support/fake_import_clis"
require_relative "../support/script_files"
require_relative "../support/unbundled_process"

RSpec.describe "cli/bin/import-linear" do
  include ScriptFiles
  include UnbundledProcess

  def script
    File.expand_path("../../bin/import-linear", __dir__)
  end

  def install_clis(dir, hprb_output: nil)
    issues = [FakeImportClis.linear_issue(1),
      FakeImportClis.linear_issue(2, comments: ["hi"])]
    write_file(File.join(dir, "view.json"), JSON.generate(issues))
    write_script(File.join(dir, "shims/linear"), <<~SH)
      #!/bin/sh
      echo "$*" >> "$CALL_LOG"
      if [ -n "${LINEAR_FAIL:-}" ]; then
        echo "✗ Failed to query issues: Team not found: NOPE" >&2
        exit 3
      fi
      case "$2" in
        query)
          if [ -n "${LINEAR_OOPS:-}" ]; then echo oops; exit 0; fi
          echo '[{"identifier":"HPRB-1"},{"identifier":"HPRB-2"}]' ;;
        view) cat "$VIEW_JSON" ;;
      esac
    SH
    write_script(File.join(dir, "shims/hprb"), <<~SH)
      #!/bin/sh
      echo "hprb $*" >> "$CALL_LOG"
      case "$*" in
        "--json --version") echo '{"version":"0.11.1"}' ;;
        "--json project list")
          echo '{"projects":[{"key":"HPRB","name":"HPRB"}]}' ;;
        "--json issue list --project HPRB --all") echo '{"issues":[]}' ;;
        "--json label list") #{hprb_output || "echo '{\"labels\":[]}'"} ;;
        "--json issue create --project HPRB "*)
          [ -n "${CREATE_HANGS:-}" ] && exec sleep 1
          n=$(( $(cat "$COUNTER" 2>/dev/null || echo 0) + 1 ))
          echo "$n" > "$COUNTER"
          printf '{"issue":{"identifier":"HPRB-%s"}}\n' "$n" ;;
        "--json issue comment add HPRB-2 --body-file "*)
          echo "body $(cat "$7")" >> "$CALL_LOG"
          echo '{"comment":{}}' ;;
        *) echo "unexpected hprb $*" >&2; exit 9 ;;
      esac
    SH
  end

  def run_script(env, *args)
    popen_unbundled(env, script, *args) do |stdin, stdout, stderr, waiter|
      stdin.close
      out = Thread.new { stdout.read }
      err = Thread.new { stderr.read }
      begin
        Timeout.timeout(2) { [out.value, err.value, waiter.value] }
      ensure
        Process.kill("KILL", waiter.pid) if waiter.alive?
      end
    end
  end

  def import(dir, *args, env: {}, **install)
    install_clis(dir, **install)
    log = File.join(dir, "calls.log")
    base = {
      "PATH" => unbundled_path(File.join(dir, "shims")),
      "CALL_LOG" => log, "VIEW_JSON" => File.join(dir, "view.json"),
      "COUNTER" => File.join(dir, "counter")
    }
    out, err, status = run_script(base.merge(env), *args)
    calls = File.exist?(log) ? File.readlines(log, chomp: true) : []
    [out, err, status.exitstatus, calls]
  end

  it "prints the help and exits 0 without calling either CLI" do
    Dir.mktmpdir do |dir|
      out, err, status, calls = import(dir, "--help")

      expect([status, err, calls]).to eq([0, "", []])
      expect(out).to include("import-linear --team KEY --project KEY")
      expect(out).to include("dry run").and include("API token")
    end
  end

  it "prints the usage and exits 2 for a missing flag" do
    Dir.mktmpdir do |dir|
      out, err, status, calls = import(dir, "--team", "HPRB")

      expect([out, status, calls]).to eq(["", 2, []])
      expect(err).to include("Usage: import-linear")
    end
  end

  it "plans the import of a team of two issues in a dry run" do
    Dir.mktmpdir do |dir|
      out, err, status, calls = import(
        dir, "--team", "HPRB", "--project", "HPRB", "--dry-run"
      )

      expect([err, status]).to eq(["", 0])
      expect(out).to start_with(
        "create HPRB-1 Issue 1\ncreate HPRB-2 Issue 2\n" \
        "Dry run: nothing was written.\nIssues created: 2\n"
      )
      expect(calls.first).to eq("hprb --json --version")
      expect(calls.grep(/issue create|update|comment add/)).to eq([])
    end
  end

  it "imports a team of two issues in a real run" do
    Dir.mktmpdir do |dir|
      out, err, status, calls = import(
        dir, "--team", "HPRB", "--project", "HPRB"
      )

      expect([err, status]).to eq(["", 0])
      expect(out).to start_with("Issues created: 2\n")
      expect(calls.grep(/issue create/).size).to eq(2)
      expect(calls.last).to eq("body hi")
    end
  end

  it "shows the message of linear and exits 1 when linear fails" do
    Dir.mktmpdir do |dir|
      out, err, status, calls = import(
        dir, "--team", "NOPE", "--project", "HPRB",
        env: {"LINEAR_FAIL" => "1"}
      )

      expect([out, status]).to eq(["", 1])
      expect(err).to eq(
        "import-linear: linear failed: ✗ Failed to query issues: " \
        "Team not found: NOPE\n"
      )
      expect(calls.map { it.split.first }).to eq(%w[hprb issue])
    end
  end

  it "exits 1 when linear prints output that is not JSON" do
    Dir.mktmpdir do |dir|
      out, err, status, calls = import(
        dir, "--team", "HPRB", "--project", "HPRB", "--dry-run",
        env: {"LINEAR_OOPS" => "1"}
      )

      expect([out, err, status]).to eq(
        ["", "import-linear: linear printed output that is not JSON\n", 1]
      )
      expect(calls.map { it.split.first }).to eq(%w[hprb issue])
    end
  end

  it "ends a run that SIGTERM interrupts with one line and exit 1" do
    Dir.mktmpdir do |dir|
      install_clis(dir)
      log = File.join(dir, "calls.log")
      env = {
        "PATH" => unbundled_path(File.join(dir, "shims")),
        "CALL_LOG" => log, "VIEW_JSON" => File.join(dir, "view.json"),
        "COUNTER" => File.join(dir, "counter"), "CREATE_HANGS" => "1"
      }

      out, err, status = popen_unbundled(
        env, script, "--team", "HPRB", "--project", "HPRB"
      ) do |stdin, stdout, stderr, waiter|
        stdin.close
        Timeout.timeout(2.5) do
          sleep(0.01) until File.exist?(log) && File.read(log)[/issue create/]
        end
        Process.kill("TERM", waiter.pid)
        [stdout.read, stderr.read, waiter.value]
      end

      expect(File.read(log)).to include("issue create")
      expect([out, err, status.exitstatus]).to eq(
        ["", "import-linear: interrupted\n", 1]
      )
    end
  end

  it "exits 1 when hprb prints output that is not JSON" do
    Dir.mktmpdir do |dir|
      out, err, status, = import(
        dir, "--team", "HPRB", "--project", "HPRB", "--dry-run",
        hprb_output: "echo oops"
      )

      expect([out, err, status]).to eq(
        ["", "import-linear: hprb printed output that is not JSON\n", 1]
      )
    end
  end
end

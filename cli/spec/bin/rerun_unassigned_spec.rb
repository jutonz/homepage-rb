require "fileutils"
require "json"
require "timeout"
require "tmpdir"
require_relative "../support/script_files"
require_relative "../support/unbundled_process"

RSpec.describe "cli/bin/rerun-unassigned" do
  include ScriptFiles
  include UnbundledProcess

  def script
    File.expand_path("../../bin/rerun-unassigned", __dir__)
  end

  def install_gh(dir)
    write_script(File.join(dir, "shims/gh"), <<~SH)
      #!/bin/sh
      echo "$*" >> "$GH_LOG"
      if [ "$1 $2" = "run rerun" ]; then
        if [ -n "${GH_RERUN_FAIL:-}" ]; then echo boom >&2; exit 1; fi
        exit 0
      fi
      n="${2#*/attempts/}"; n="${n%%[!0-9]*}"
      if [ "$1" = api ] && [ "${3:-}" = --jq ] && [ "${4:-}" = .status ]
      then
        f="$GH_DATA/status-a$n"
        [ -f "$f" ] || exit 1
        {
          IFS= read -r first
          set --
          while IFS= read -r l || [ -n "$l" ]; do set -- "$@" "$l"; done
        } < "$f"
        printf '%s\\n' "$first"
        [ "$#" -eq 0 ] || printf '%s\\n' "$@" > "$f"
        exit 0
      fi
      case "$2" in
        */jobs*) f="$GH_DATA/jobs-a$n.json" ;;
        *) f="$GH_DATA/run-a$n.json" ;;
      esac
      [ -f "$f" ] || { echo "HTTP 404" >&2; exit 1; }
      while IFS= read -r l || [ -n "$l" ]; do printf '%s\\n' "$l"; done < "$f"
    SH
  end

  def job(conclusion: "cancelled", labels: ["self-hosted", "macos-15"],
    runner_id: 0, steps: [])
    {"conclusion" => conclusion, "labels" => labels,
     "runner_id" => runner_id, "steps" => steps}
  end

  def lost
    job
  end

  def linux(conclusion = "success")
    job(conclusion:, labels: ["ubuntu-24.04-arm"], runner_id: 7,
      steps: [{"name" => "Set up job"}])
  end

  def attempt(dir, number, jobs, conclusion: "failure",
    statuses: ["completed"])
    data = File.join(dir, "data")
    run = {"conclusion" => conclusion, "run_attempt" => number}
    write_file(File.join(data, "run-a#{number}.json"), JSON.generate(run))
    write_file(File.join(data, "jobs-a#{number}.json"),
      JSON.generate({"jobs" => jobs}))
    write_file(File.join(data, "status-a#{number}"),
      "#{statuses.join("\n")}\n")
  end

  def run_script(env, *args)
    popen_unbundled(env, script, *args) do |stdin, stdout, stderr, waiter|
      stdin.close
      out = Thread.new { stdout.read }
      err = Thread.new { stderr.read }
      begin
        Timeout.timeout(1) { [out.value, err.value, waiter.value] }
      ensure
        Process.kill("KILL", waiter.pid) if waiter.alive?
      end
    end
  end

  def rerun(dir, *args, rerun_fails: false)
    install_gh(dir)
    env = {
      "PATH" => unbundled_path(File.join(dir, "shims")),
      "GH_LOG" => File.join(dir, "gh.log"),
      "GH_DATA" => File.join(dir, "data"),
      "RERUN_POLL_SECONDS" => "0",
      "GH_RERUN_FAIL" => rerun_fails ? "1" : nil
    }
    out, err, status = run_script(
      env, *(args.empty? ? ["o/r", "99"] : args)
    )
    log = File.join(dir, "gh.log")
    calls = File.exist?(log) ? File.readlines(log, chomp: true) : []
    [out, err, status.exitstatus, calls.grep(/\Arun rerun/)]
  end

  it "re-runs three times and stops when the fourth attempt succeeds" do
    Dir.mktmpdir do |dir|
      3.times { |i| attempt(dir, i + 1, [linux, lost]) }
      attempt(dir, 4, [linux, job(conclusion: "success", runner_id: 3)],
        conclusion: "success")

      out, err, status, reruns = rerun(dir)

      expect([out, err, status, reruns]).to eq([
        ["attempt 1: the macOS job got no runner; re-running",
          "attempt 2: the macOS job got no runner; re-running",
          "attempt 3: the macOS job got no runner; re-running",
          "attempt 4: no re-run"].join("\n") + "\n",
        "", 0, ["run rerun 99 --failed --repo o/r"] * 3
      ])
    end
  end

  it "makes no fourth re-run when every attempt lost its runner" do
    Dir.mktmpdir do |dir|
      4.times { |i| attempt(dir, i + 1, [lost]) }

      out, _err, status, reruns = rerun(dir)

      expect([out.lines.last, status, reruns.size]).to eq([
        "attempt 4: no re-run\n", 0, 3
      ])
    end
  end

  it "makes no re-run when the Linux job failed" do
    Dir.mktmpdir do |dir|
      attempt(dir, 1, [linux("failure"), lost])

      out, _err, _status, reruns = rerun(dir)

      expect([out, reruns]).to eq(["attempt 1: no re-run\n", []])
    end
  end

  it "makes no re-run when the unassigned job is not on macOS" do
    Dir.mktmpdir do |dir|
      attempt(dir, 1, [job(labels: ["ubuntu-24.04-arm"])])

      out, _err, _status, reruns = rerun(dir)

      expect([out, reruns]).to eq(["attempt 1: no re-run\n", []])
    end
  end

  it "makes no re-run when the cancelled job ran on a runner" do
    Dir.mktmpdir do |dir|
      attempt(dir, 1, [job(runner_id: 3)])

      out, _err, _status, reruns = rerun(dir)

      expect([out, reruns]).to eq(["attempt 1: no re-run\n", []])
    end
  end

  it "makes no re-run when the cancelled job has steps" do
    Dir.mktmpdir do |dir|
      attempt(dir, 1, [job(steps: [{"name" => "Set up job"}])])

      out, _err, _status, reruns = rerun(dir)

      expect([out, reruns]).to eq(["attempt 1: no re-run\n", []])
    end
  end

  it "makes no re-run when a job timed out" do
    Dir.mktmpdir do |dir|
      attempt(dir, 1, [job(conclusion: "timed_out")])

      out, _err, _status, reruns = rerun(dir)

      expect([out, reruns]).to eq(["attempt 1: no re-run\n", []])
    end
  end

  it "makes no re-run when a lost job comes with a timed-out job" do
    Dir.mktmpdir do |dir|
      attempt(dir, 1, [lost, job(conclusion: "timed_out", runner_id: 3,
        steps: [{"name" => "Build hprb"}])])

      out, _err, _status, reruns = rerun(dir)

      expect([out, reruns]).to eq(["attempt 1: no re-run\n", []])
    end
  end

  it "makes no re-run when a lost job comes with a startup failure" do
    Dir.mktmpdir do |dir|
      attempt(dir, 1, [lost, job(conclusion: "startup_failure",
        runner_id: 3, steps: [{"name" => "Build hprb"}])])

      out, _err, _status, reruns = rerun(dir)

      expect([out, reruns]).to eq(["attempt 1: no re-run\n", []])
    end
  end

  it "re-runs when the lost job has no runner id" do
    Dir.mktmpdir do |dir|
      attempt(dir, 1, [job(runner_id: nil)])
      attempt(dir, 2, [linux], conclusion: "success")

      out, _err, _status, reruns = rerun(dir)

      expect([out.lines.first, reruns.size]).to eq([
        "attempt 1: the macOS job got no runner; re-running\n", 1
      ])
    end
  end

  it "makes no re-run when a person cancelled the run" do
    Dir.mktmpdir do |dir|
      attempt(dir, 1, [lost], conclusion: "cancelled")

      out, _err, _status, reruns = rerun(dir)

      expect([out, reruns]).to eq(["attempt 1: no re-run\n", []])
    end
  end

  it "makes no re-run when no job failed" do
    Dir.mktmpdir do |dir|
      attempt(dir, 1, [linux])

      out, _err, _status, reruns = rerun(dir)

      expect([out, reruns]).to eq(["attempt 1: no re-run\n", []])
    end
  end

  it "waits for the attempt to complete before it decides" do
    Dir.mktmpdir do |dir|
      attempt(dir, 1, [lost], statuses: %w[queued in_progress completed])
      attempt(dir, 2, [linux], conclusion: "success")

      out, _err, _status, reruns = rerun(dir)

      polls = File.readlines(File.join(dir, "gh.log"), chomp: true)
        .grep(/--jq/)
      expect([out.lines.first, reruns.size, polls.size]).to eq([
        "attempt 1: the macOS job got no runner; re-running\n", 1, 4
      ])
    end
  end

  it "asks for the jobs of an attempt 100 to a page" do
    Dir.mktmpdir do |dir|
      attempt(dir, 1, [linux])

      rerun(dir)

      calls = File.readlines(File.join(dir, "gh.log"), chomp: true)
      expect(calls).to include(
        "api repos/o/r/actions/runs/99/attempts/1/jobs?per_page=100"
      )
    end
  end

  it "fails when gh cannot re-run the job" do
    Dir.mktmpdir do |dir|
      attempt(dir, 1, [lost])

      out, err, status, _reruns = rerun(dir, rerun_fails: true)

      expect([out, err, status]).to eq([
        "", "rerun-unassigned: gh run rerun 99: boom\n", 1
      ])
    end
  end

  it "fails when gh cannot read the attempt" do
    Dir.mktmpdir do |dir|
      write_file(File.join(dir, "data", "status-a1"), "completed\n")

      _out, err, status, _reruns = rerun(dir)

      expect([err, status]).to eq([
        "rerun-unassigned: gh api repos/o/r/actions/runs/99/attempts/1: " \
          "HTTP 404\n", 1
      ])
    end
  end

  it "fails with usage when it gets three arguments" do
    Dir.mktmpdir do |dir|
      out, err, status, _reruns = rerun(dir, "o/r", "99", "x")

      expect([out, err, status]).to eq([
        "", "rerun-unassigned: usage: rerun-unassigned REPO RUN_ID\n", 1
      ])
    end
  end

  it "fails with usage when it gets no run id" do
    Dir.mktmpdir do |dir|
      out, err, status, _reruns = rerun(dir, "o/r")

      expect([out, err, status]).to eq([
        "", "rerun-unassigned: usage: rerun-unassigned REPO RUN_ID\n", 1
      ])
    end
  end
end

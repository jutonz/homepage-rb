require "fileutils"
require "json"
require "open3"
require_relative "../support/git_repo"
require_relative "../support/mutineer_report"

RSpec.describe "bin/mutate" do
  include GitRepo
  include MutineerReport

  def survivor
    mutant(subject: "Tap#run", file: "bin/tap-due", line: 3,
      operator: "comparison")
  end

  def library_survivor
    mutant(subject: "Hprb::Client#get", file: "lib/hprb/client.rb", line: 7,
      operator: "return_nil")
  end

  def with_repo(app_report:, cli_report:, library_report: nil)
    with_git_repo do |repo|
      FileUtils.mkdir_p(File.join(repo, "bin"))
      FileUtils.cp(real("bin/mutate"), File.join(repo, "bin/mutate"))
      FileUtils.mkdir_p(File.join(repo, "lib/dev"))
      %w[mutation_gate.rb mutation_progress.rb].each do |name|
        FileUtils.cp(real("lib/dev/#{name}"),
          File.join(repo, "lib/dev/#{name}"))
      end
      write(repo, "app/models/user.rb", "# changed\n")
      write(repo, "spec/models/user_spec.rb", "# spec\n")
      write(repo, "cli/spec/bin/tap_due_spec.rb", "# spec\n")
      write(repo, "cli/bin/tap-due", "#!/usr/bin/env ruby\nputs(1)\n")
      write(repo, "shims/app.json", app_report)
      write(repo, "shims/cli.json", cli_report)
      if library_report
        write(repo, "cli/lib/hprb/client.rb", "# changed\n")
        write(repo, "shims/cli-lib.json", library_report)
      end
      yield(repo)
    end
  end

  def real(path)
    File.expand_path("../../#{path}", __dir__)
  end

  def run_mutate(repo, *args, env: {})
    shims = File.join(repo, "shims")
    Bundler.with_original_env do
      env = {
        "PATH" => "#{shims}:#{ENV.fetch("PATH")}",
        "BUNDLE_GEMFILE" => real("Gemfile"),
        "TASK_PROGRESS_DIR" => File.join(repo, "progress"),
        **env
      }
      Open3.capture3(env, "ruby", "bin/mutate", *args, chdir: repo)
    end
  end

  def install_shim(repo, app_json: File.join(repo, "shims/app.json"),
    cli_json: File.join(repo, "shims/cli.json"),
    library_json: File.join(repo, "shims/cli-lib.json"), status: 0)
    write(repo, "shims/bundle", <<~SH)
      #!/bin/sh
      echo "$PWD $*" >> "#{repo}/calls.log"
      echo "${RAILS_ENV-unset} ${COVERAGE-unset}" \\
        "${GEM_HOME-unset} ${GEM_PATH-unset}" >> "#{repo}/env.log"
      out=""
      while [ $# -gt 0 ]; do
        [ "$1" = "--output" ] && out="$2"
        shift
      done
      case "$out" in
        *app.json) src="#{app_json}" ;;
        *cli-lib.json) src="#{library_json}" ;;
        *cli.json) src="#{cli_json}" ;;
      esac
      [ -n "$src" ] && [ -f "$src" ] && cp "$src" "$out"
      exit #{status}
    SH
    File.chmod(0o755, File.join(repo, "shims/bundle"))
  end

  it "prints a heading and verdict per source and passes when both pass" do
    with_repo(app_report: report, cli_report: report) do |repo|
      install_shim(repo)

      out, _err, status = run_mutate(repo)

      calls = File.readlines(File.join(repo, "calls.log"))
      expect(status.exitstatus).to eq(0)
      expect(out).to eq(<<~TEXT)
        == app/
        No surviving or uncovered mutations.
        == cli/bin/
        No surviving or uncovered mutations.
      TEXT
      expect(calls.size).to eq(2)
      expect(calls.first).to start_with("#{repo} exec mutineer run app ")
      expect(calls.last).to start_with(
        "#{File.join(repo, "cli")} exec mutineer run bin/tap-due "
      )
    end
  end

  it "runs all three sources and fails on a cli/lib survivor" do
    with_repo(app_report: report, cli_report: report,
      library_report: report(survivors: [library_survivor])) do |repo|
      install_shim(repo)

      out, _err, status = run_mutate(repo)

      calls = File.readlines(File.join(repo, "calls.log"))
      expect(status.exitstatus).to eq(1)
      expect(out).to eq(<<~TEXT)
        == app/
        No surviving or uncovered mutations.
        == cli/bin/
        No surviving or uncovered mutations.
        == cli/lib/
        Survived (1):
          cli/lib/hprb/client.rb:7 return_nil Hprb::Client#get (abc123def456)
      TEXT
      expect(calls.size).to eq(3)
      expect(calls.last).to start_with(
        "#{File.join(repo, "cli")} exec mutineer run lib/hprb/client.rb "
      )
    end
  end

  it "passes when a clean cli/lib run is the only source" do
    with_repo(app_report: report, cli_report: report,
      library_report: report) do |repo|
      FileUtils.rm_rf(File.join(repo, "app"))
      FileUtils.rm_f(File.join(repo, "cli/bin/tap-due"))
      install_shim(repo)

      out, _err, status = run_mutate(repo)

      expect(status.exitstatus).to eq(0)
      expect(out).to eq(
        "== cli/lib/\nNo surviving or uncovered mutations.\n"
      )
    end
  end

  it "runs the cli step and fails when the app step fails" do
    with_repo(app_report: report(survivors: [{**survivor, file: "x.rb"}]),
      cli_report: report) do |repo|
      install_shim(repo)

      out, _err, status = run_mutate(repo)

      expect(status.exitstatus).to eq(1)
      expect(out).to include("Survived (1):\n  x.rb:3 comparison")
      expect(out).to end_with(
        "== cli/bin/\nNo surviving or uncovered mutations.\n"
      )
    end
  end

  it "lists a cli survivor under its repo path and fails" do
    with_repo(app_report: report,
      cli_report: report(survivors: [survivor])) do |repo|
      install_shim(repo)

      out, _err, status = run_mutate(repo)

      expect(status.exitstatus).to eq(1)
      expect(out).to end_with(
        "== cli/bin/\nSurvived (1):\n" \
        "  cli/bin/tap-due:3 comparison Tap#run (abc123def456)\n"
      )
    end
  end

  it "fails when mutineer writes no report" do
    with_repo(app_report: report, cli_report: report) do |repo|
      install_shim(repo, cli_json: File.join(repo, "missing.json"))
      write(repo, "tmp/mutineer/cli.json", report)

      out, err, status = run_mutate(repo)

      expect(status.exitstatus).to eq(1)
      expect(err).to eq(
        "mutineer wrote no report to #{repo}/tmp/mutineer/cli.json\n"
      )
      expect(out).to eq(
        "== app/\nNo surviving or uncovered mutations.\n== cli/bin/\n"
      )
    end
  end

  it "runs mutineer in the test env with coverage off" do
    with_repo(app_report: report, cli_report: report) do |repo|
      install_shim(repo)

      run_mutate(repo, env: {"RAILS_ENV" => "development",
                             "COVERAGE" => "true"})

      expect(File.readlines(File.join(repo, "env.log"), chomp: true))
        .to eq(["test unset unset unset", "test unset unset unset"])
    end
  end

  it "runs mutineer without the caller's GEM_HOME and GEM_PATH" do
    with_repo(app_report: report, cli_report: report) do |repo|
      install_shim(repo)
      write(repo, "other-gems/bin/bundle", "#!/bin/sh\nexit 1\n")
      File.chmod(0o755, File.join(repo, "other-gems/bin/bundle"))
      gem_env = {"GEM_HOME" => File.join(repo, "other-gems"),
                 "GEM_PATH" => Gem.path.join(File::PATH_SEPARATOR)}
      baseline_out, baseline_err, baseline_status = run_mutate(repo)
      baseline_calls = File.read(File.join(repo, "calls.log"))
      FileUtils.rm(File.join(repo, "calls.log"))
      FileUtils.rm(File.join(repo, "env.log"))

      out, err, status = run_mutate(repo, env: gem_env)

      expect(File.readlines(File.join(repo, "env.log"), chomp: true))
        .to eq(["test unset unset unset", "test unset unset unset"])
      expect([out, err, status.exitstatus])
        .to eq([baseline_out, baseline_err, baseline_status.exitstatus])
      expect(File.read(File.join(repo, "calls.log"))).to eq(baseline_calls)
    end
  end

  it "fails when mutineer exits non-zero with a clean report" do
    with_repo(app_report: report, cli_report: report) do |repo|
      install_shim(repo, status: 1)

      out, _err, status = run_mutate(repo)

      expect(status.exitstatus).to eq(1)
      expect(out).to eq(<<~TEXT)
        == app/
        No surviving or uncovered mutations.
        == cli/bin/
        No surviving or uncovered mutations.
      TEXT
    end
  end

  it "splits named specs from mutineer arguments at --" do
    with_repo(app_report: report, cli_report: report) do |repo|
      install_shim(repo)

      _out, _err, status = run_mutate(repo, "spec/x_spec.rb", "--",
        "--only", "X")

      calls = File.readlines(File.join(repo, "calls.log"), chomp: true)
      expect(status.exitstatus).to eq(0)
      expect(calls.size).to eq(2)
      expect(calls.map { it.scan(/--test (\S+)/).flatten }).to eq([
        ["spec/x_spec.rb"], ["spec/bin/tap_due_spec.rb"]
      ])
      expect(calls.map { it.end_with?(" --only X") }).to eq([true, true])
    end
  end

  it "fails on a cli script with no spec and still runs the app step" do
    with_repo(app_report: report, cli_report: report) do |repo|
      FileUtils.rm(File.join(repo, "cli/spec/bin/tap_due_spec.rb"))
      install_shim(repo)

      out, _err, status = run_mutate(repo)

      expect(status.exitstatus).to eq(1)
      expect(out).to eq(<<~TEXT)
        == app/
        No surviving or uncovered mutations.
        No spec for cli/bin/tap-due. Add cli/spec/bin/tap_due_spec.rb.
      TEXT
      expect(File.readlines(File.join(repo, "calls.log")).size).to eq(1)
    end
  end

  it "skips with exit zero when nothing changed" do
    with_repo(app_report: report, cli_report: report) do |repo|
      FileUtils.rm_rf(File.join(repo, "app"))
      FileUtils.rm_rf(File.join(repo, "cli"))
      install_shim(repo, app_json: "", cli_json: "")

      out, _err, status = run_mutate(repo)

      expect(status.exitstatus).to eq(0)
      expect(out).to eq("Nothing to mutate: no Ruby changed under app/, " \
        "cli/bin/ or cli/lib/ since main.\n")
      expect(File.exist?(File.join(repo, "calls.log"))).to be(false)
    end
  end
end

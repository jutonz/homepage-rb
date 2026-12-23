require "fileutils"
require "open3"
require_relative "../support/git_repo"
require_relative "../support/mutineer_report"

RSpec.describe "bin/mutate" do
  include GitRepo
  include MutineerReport

  def with_repo(app_report:, cli_report:)
    with_git_repo do |repo|
      FileUtils.mkdir_p(File.join(repo, "bin"))
      FileUtils.cp(real("bin/mutate"), File.join(repo, "bin/mutate"))
      FileUtils.mkdir_p(File.join(repo, "lib/dev"))
      %w[mutation_gate.rb mutation_progress.rb
        mutation_runner.rb].each do |name|
        FileUtils.cp(real("lib/dev/#{name}"),
          File.join(repo, "lib/dev/#{name}"))
      end
      write(repo, "app/models/user.rb", "# changed\n")
      write(repo, "spec/models/user_spec.rb", "# spec\n")
      write(repo, "cli/spec/bin/tap_due_spec.rb", "# spec\n")
      write(repo, "cli/bin/tap-due", "#!/usr/bin/env ruby\nputs(1)\n")
      write(repo, "shims/app.json", app_report)
      write(repo, "shims/cli.json", cli_report)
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

  def install_shim(repo, status: 0)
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
        *app.json) src="#{repo}/shims/app.json" ;;
        *cli.json) src="#{repo}/shims/cli.json" ;;
      esac
      [ -n "$src" ] && [ -f "$src" ] && cp "$src" "$out"
      exit #{status}
    SH
    File.chmod(0o755, File.join(repo, "shims/bundle"))
  end

  it "prints a heading and verdict per source and passes when both pass" do
    with_repo(app_report: report, cli_report: report) do |repo|
      install_shim(repo)

      out, _err, status = run_mutate(repo, "spec/x_spec.rb", "--",
        "--only", "X")

      calls = File.readlines(File.join(repo, "calls.log"))
      expect(status.exitstatus).to eq(0)
      expect(out).to eq(<<~TEXT)
        == app/
        No surviving or uncovered mutations.
        == cli/bin/
        No surviving or uncovered mutations.
      TEXT
      expect(calls.size).to eq(2)
      expect(calls.map { it.end_with?(" --only X\n") }).to eq([true, true])
      expect(calls.first).to start_with("#{repo} exec mutineer run app ")
      expect(calls.last).to start_with(
        "#{File.join(repo, "cli")} exec mutineer run bin/tap-due "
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
end

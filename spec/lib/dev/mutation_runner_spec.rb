require "json"
require "stringio"
require "tmpdir"
require_relative "../../../lib/dev/mutation_runner"
require_relative "../../support/mutineer_report"

RSpec.describe MutationRunner do
  include MutineerReport

  def survivor
    mutant(subject: "Tap#run", file: "bin/tap-due", line: 3,
      operator: "comparison")
  end

  def run_step(root, source, report_json: report, chdir: root, prefix: "")
    step = MutationGate::Run.new(
      source:, chdir:, prefix:,
      argv: ["bundle", "exec", "mutineer", "run", source],
      report: File.join(root, "tmp/mutineer/#{source.tr("/", "-")}.json")
    )
    reports[source] = [step.report, report_json]
    step
  end

  def reports
    @reports ||= {}
  end

  def calls
    @calls ||= []
  end

  def fake_spawn(success: true)
    lambda do |env, argv, chdir, err|
      calls << {env:, argv:, chdir:}
      path, body = reports.fetch(argv.last)
      File.write(path, body) if body
      err.puts("[mutineer] 1/2 mutants done")
      success
    end
  end

  def build_runner(root, steps, out:, err:, spawn: fake_spawn, plans: [])
    plan = lambda do |plan_root, report_dir, specs, passthrough|
      plans << {root: plan_root, report_dir:, specs:, passthrough:}
      steps
    end
    progress = lambda do |count|
      MutationProgress.new(path: File.join(root, "progress/mutate.json"),
        title: "bin/mutate", steps: count)
    end
    MutationRunner.new(root:, out:, err:, progress:, spawn:, plan:)
  end

  def progress_state(root)
    JSON.parse(File.read(File.join(root, "progress/mutate.json")))
  end

  it "passes with one clean run" do
    Dir.mktmpdir do |root|
      out = StringIO.new
      runner = build_runner(root, [run_step(root, "app")], out:,
        err: StringIO.new)

      passed = runner.call([])

      expect(passed).to be(true)
      expect(out.string).to eq(
        "== app/\nNo surviving or uncovered mutations.\n"
      )
      expect(progress_state(root)["state"]).to eq("done")
    end
  end

  it "spawns each run with the test env, its argv and its chdir" do
    Dir.mktmpdir do |root|
      cli = File.join(root, "cli")
      steps = [run_step(root, "app"),
        run_step(root, "cli/bin", chdir: cli)]
      runner = build_runner(root, steps, out: StringIO.new,
        err: StringIO.new)

      runner.call([])

      expect(calls).to eq([
        {env: MutationRunner::MUTINEER_ENV,
         argv: %w[bundle exec mutineer run app], chdir: root},
        {env: MutationRunner::MUTINEER_ENV,
         argv: %w[bundle exec mutineer run cli/bin], chdir: cli}
      ])
      expect(MutationRunner::MUTINEER_ENV).to eq(
        "RAILS_ENV" => "test", "COVERAGE" => nil,
        "CI" => nil, "GEM_HOME" => nil, "GEM_PATH" => nil
      )
    end
  end

  it "fails and prints the survivor when the last run has one" do
    Dir.mktmpdir do |root|
      steps = [run_step(root, "app"),
        run_step(root, "cli/lib",
          report_json: report(survivors: [survivor]))]
      out = StringIO.new
      runner = build_runner(root, steps, out:, err: StringIO.new)

      passed = runner.call([])

      expect(passed).to be(false)
      expect(calls.size).to eq(2)
      expect(out.string).to eq(<<~TEXT)
        == app/
        No surviving or uncovered mutations.
        == cli/lib/
        Survived (1):
          bin/tap-due:3 comparison Tap#run (abc123def456)
      TEXT
      expect(progress_state(root)["state"]).to eq("failed")
    end
  end

  it "prints the verdict under the step heading" do
    Dir.mktmpdir do |root|
      step = run_step(root, "cli/bin", prefix: "cli/",
        report_json: report(survivors: [survivor]))
      out = StringIO.new
      runner = build_runner(root, [step], out:, err: StringIO.new)

      runner.call([])

      expect(out.string).to eq(
        "== cli/bin/\nSurvived (1):\n" \
        "  cli/bin/tap-due:3 comparison Tap#run (abc123def456)\n"
      )
    end
  end

  it "runs every step after a failing one and fails" do
    Dir.mktmpdir do |root|
      steps = [
        run_step(root, "app", report_json: report(survivors: [survivor])),
        run_step(root, "cli/bin")
      ]
      out = StringIO.new
      runner = build_runner(root, steps, out:, err: StringIO.new)

      passed = runner.call([])

      expect(passed).to be(false)
      expect(calls.size).to eq(2)
      expect(out.string).to end_with(
        "== cli/bin/\nNo surviving or uncovered mutations.\n"
      )
    end
  end

  it "fails when the spawn reports failure with a clean report" do
    Dir.mktmpdir do |root|
      runner = build_runner(root, [run_step(root, "app")],
        out: StringIO.new, err: StringIO.new,
        spawn: fake_spawn(success: false))

      passed = runner.call([])

      expect(passed).to be(false)
    end
  end

  it "warns and fails when the run writes no report" do
    Dir.mktmpdir do |root|
      step = run_step(root, "cli/bin", report_json: nil)
      FileUtils.mkdir_p(File.dirname(step.report))
      File.write(step.report, report)
      out = StringIO.new
      err = StringIO.new
      runner = build_runner(root, [step], out:, err:)

      passed = runner.call([])

      expect(passed).to be(false)
      expect(File.exist?(step.report)).to be(false)
      expect(out.string).to eq("== cli/bin/\n")
      expect(err.string).to eq(
        "[mutineer] 1/2 mutants done\n" \
        "mutineer wrote no report to #{step.report}\n"
      )
    end
  end

  it "prints a failing Skip and still runs the other steps" do
    Dir.mktmpdir do |root|
      steps = [
        run_step(root, "app"),
        MutationGate::Skip.new(message: "No spec for cli/bin/tap-due.",
          success: false)
      ]
      out = StringIO.new
      runner = build_runner(root, steps, out:, err: StringIO.new)

      passed = runner.call([])

      expect(passed).to be(false)
      expect(calls.size).to eq(1)
      expect(out.string).to eq(<<~TEXT)
        == app/
        No surviving or uncovered mutations.
        No spec for cli/bin/tap-due.
      TEXT
    end
  end

  it "prints a passing Skip, spawns nothing and passes" do
    Dir.mktmpdir do |root|
      skip = MutationGate::Skip.new(message: "Nothing to mutate.",
        success: true)
      out = StringIO.new
      runner = build_runner(root, [skip], out:, err: StringIO.new)

      passed = runner.call([])

      expect(passed).to be(true)
      expect(calls).to eq([])
      expect(out.string).to eq("Nothing to mutate.\n")
      expect(File.exist?(File.join(root, "progress/mutate.json")))
        .to be(false)
    end
  end

  it "splits ARGV into specs and passthrough at --" do
    Dir.mktmpdir do |root|
      plans = []
      runner = build_runner(root, [], out: StringIO.new, err: StringIO.new,
        plans:)

      runner.call(["spec/x_spec.rb", "--", "--only", "X"])

      expect(plans).to eq([
        {root:, report_dir: File.join(root, "tmp/mutineer"),
         specs: ["spec/x_spec.rb"], passthrough: ["--only", "X"]}
      ])
    end
  end

  it "passes all of ARGV as specs when it has no --" do
    Dir.mktmpdir do |root|
      plans = []
      runner = build_runner(root, [], out: StringIO.new, err: StringIO.new,
        plans:)

      runner.call(["spec/y_spec.rb"])

      expect(plans).to eq([
        {root:, report_dir: File.join(root, "tmp/mutineer"),
         specs: ["spec/y_spec.rb"], passthrough: []}
      ])
    end
  end

  it "counts the progress steps from the runs and not the skips" do
    Dir.mktmpdir do |root|
      steps = [
        MutationGate::Skip.new(message: "skipped", success: true),
        run_step(root, "app")
      ]
      runner = build_runner(root, steps, out: StringIO.new,
        err: StringIO.new)

      runner.call([])

      expect(progress_state(root)["detail"]).to eq("app/ · step 1/1")
    end
  end
end

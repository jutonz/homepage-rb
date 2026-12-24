# typed: strict

require "fileutils"
require "sorbet-runtime"
require_relative "mutation_gate"
require_relative "mutation_progress"

class MutationRunner
  extend T::Sig

  MUTINEER_ENV = T.let(
    {"RAILS_ENV" => "test", "COVERAGE" => nil,
     "CI" => nil, "GEM_HOME" => nil, "GEM_PATH" => nil}.freeze,
    T::Hash[String, T.nilable(String)]
  )

  Spawn = T.type_alias do
    T.proc.params(
      env: T::Hash[String, T.nilable(String)],
      argv: T::Array[String],
      chdir: String,
      err: IO
    ).returns(T::Boolean)
  end

  Plan = T.type_alias do
    T.proc.params(
      root: String,
      report_dir: String,
      specs: T::Array[String],
      passthrough: T::Array[String]
    ).returns(T::Array[T.any(MutationGate::Run, MutationGate::Skip)])
  end

  DEFAULT_PLAN = T.let(
    lambda do |root, report_dir, specs, passthrough|
      MutationGate.plan(root:, base: "main", report_dir:, specs:,
        passthrough:)
    end,
    Plan
  )

  sig do
    params(
      root: String,
      out: T.any(IO, StringIO),
      err: T.any(IO, StringIO),
      progress: T.proc.params(steps: Integer).returns(MutationProgress),
      spawn: Spawn,
      plan: Plan
    ).void
  end
  def initialize(root:, out:, err:, progress:, spawn:,
    plan: DEFAULT_PLAN)
    @root = root
    @out = out
    @err = err
    @progress = progress
    @spawn = spawn
    @plan = plan
  end

  sig { params(argv: T::Array[String]).returns(T::Boolean) }
  def call(argv)
    separator = argv.index("--")
    specs = separator ? argv.take(separator) : argv
    passthrough = separator ? argv.drop(separator + 1) : []
    steps = @plan.call(@root, File.join(@root, "tmp/mutineer"),
      specs, passthrough)
    runs = steps.grep(MutationGate::Run)
    progress = @progress.call(runs.size)

    passed = T.let(false, T::Boolean)
    begin
      passed = steps.map { |step| run_step(step, runs, progress) }.all?
    ensure
      progress.finish(passed:) unless runs.empty?
    end
    passed
  end

  private

  sig do
    params(
      step: T.any(MutationGate::Run, MutationGate::Skip),
      runs: T::Array[MutationGate::Run],
      progress: MutationProgress
    ).returns(T::Boolean)
  end
  def run_step(step, runs, progress)
    if step.is_a?(MutationGate::Skip)
      @out.puts(step.message)
      return step.success
    end

    @out.puts("== #{step.source}/")
    progress.start(runs.index(step).to_i + 1, step.source)
    FileUtils.rm_f(step.report)
    FileUtils.mkdir_p(File.dirname(step.report))
    mutineer_ok = spawn_following(step, progress)
    unless File.exist?(step.report)
      @err.puts("mutineer wrote no report to #{step.report}")
      return false
    end

    verdict = step.verdict(File.read(step.report))
    @out.puts(verdict)
    verdict.passed? && mutineer_ok
  end

  sig do
    params(step: MutationGate::Run, progress: MutationProgress)
      .returns(T::Boolean)
  end
  def spawn_following(step, progress)
    reader, writer = IO.pipe
    child = Thread.new do
      @spawn.call(MUTINEER_ENV, step.argv, step.chdir, writer)
    ensure
      writer.close
    end
    progress.follow(reader, echo: @err)
    reader.close
    child.value
  end
end

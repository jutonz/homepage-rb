# typed: strict

require "json"
require "open3"
require "sorbet-runtime"

class MutationGate
  extend T::Sig

  SOURCE = "app"
  CLI = "cli"
  SCRIPTS = "cli/bin"
  LIBRARY = "cli/lib"
  LIBRARY_SPECS = "spec/hprb"
  LIBRARY_BOOT = "lib/hprb/cli.rb"
  APP_JOBS = "4"
  TEST_COMMAND = "bundle exec rspec --order defined %{files}"

  class Run < T::Struct
    extend T::Sig

    const :source, String
    const :chdir, String
    const :argv, T::Array[String]
    const :report, String
    const :prefix, String, default: ""

    sig { params(json: String).returns(Verdict) }
    def verdict(json)
      MutationGate.verdict(json, prefix:)
    end
  end

  class Skip < T::Struct
    const :message, String
    const :success, T::Boolean
  end

  class Changes < T::Struct
    extend T::Sig

    const :files, T::Array[String]
    const :merge_base, String

    sig { params(root: String, base: String).returns(Changes) }
    def self.from_git(root:, base:)
      merge_base = T.must(git(root, "merge-base", base, "HEAD").first)
      files = git(root, "diff", "--name-only", "--diff-filter=d", merge_base) +
        git(root, "ls-files", "--others", "--exclude-standard")
      new(files: files.uniq, merge_base:)
    end

    sig { params(root: String, args: String).returns(T::Array[String]) }
    def self.git(root, *args)
      out, err, status = T.unsafe(Open3).capture3("git", *args, chdir: root)
      raise("git #{args.join(" ")} failed: #{err}") unless status.success?

      out.lines(chomp: true)
    end
    private_class_method :git
  end

  class Mutant < T::Struct
    extend T::Sig

    const :file, String
    const :line, Integer
    const :operator, String
    const :subject, String
    const :id, String

    sig do
      params(entry: T::Hash[String, T.untyped], prefix: String)
        .returns(Mutant)
    end
    def self.from_report(entry, prefix = "")
      new(
        file: "#{prefix}#{entry.fetch("file")}",
        line: entry.fetch("line"),
        operator: entry.fetch("operator"),
        subject: entry.fetch("subject"),
        id: entry.fetch("id")
      )
    end

    sig { returns(String) }
    def to_s
      "#{file}:#{line} #{operator} #{subject} (#{id})"
    end
  end

  class Unscored < T::Struct
    extend T::Sig

    const :file, T.nilable(String)
    const :line, T.nilable(Integer)
    const :status, String
    const :subject, T.nilable(String)
    const :id, T.nilable(String)
    const :details, T.nilable(String)

    sig do
      params(entry: T::Hash[String, T.untyped], prefix: String)
        .returns(Unscored)
    end
    def self.from_report(entry, prefix = "")
      file = entry.fetch("file")
      new(
        file: file ? "#{prefix}#{file}" : nil,
        line: entry.fetch("line"),
        status: entry.fetch("status"),
        subject: entry.fetch("subject"),
        id: entry.fetch("id"),
        details: entry.fetch("details")
      )
    end

    sig { returns(String) }
    def to_s
      text = file ? "#{file}:#{line} #{status} #{subject} (#{id})" : status
      details ? "#{text}: #{details}" : text
    end
  end

  class Verdict < T::Struct
    extend T::Sig

    const :survivors, T::Array[Mutant]
    const :uncovered, T::Array[Mutant]
    const :unscored, T::Array[Unscored]
    const :unplaceable, T::Array[Mutant]
    const :ran_at_load, T::Array[Mutant]

    sig { returns(T::Boolean) }
    def passed?
      survivors.empty? && uncovered.empty? && unscored.empty?
    end

    sig { returns(String) }
    def to_s
      [failures, listing("Unplaceable", unplaceable),
        listing("Ran at load", ran_at_load)].join
    end

    private

    sig { returns(String) }
    def failures
      return "No surviving or uncovered mutations.\n" if passed?

      [
        listing("Survived", survivors),
        listing("No coverage", uncovered),
        listing("No verdict", unscored)
      ].join
    end

    sig do
      params(
        title: String,
        mutants: T::Array[T.any(Mutant, Unscored)]
      ).returns(String)
    end
    def listing(title, mutants)
      return "" if mutants.empty?

      lines = mutants.map { |mutant| "  #{mutant}\n" }
      "#{title} (#{mutants.size}):\n#{lines.join}"
    end
  end

  sig do
    params(
      root: String,
      base: String,
      report_dir: String,
      specs: T::Array[String],
      passthrough: T::Array[String]
    ).returns(T::Array[T.any(Run, Skip)])
  end
  def self.plan(root:, base:, report_dir:, specs: [], passthrough: [])
    changes = Changes.from_git(root:, base:)
    new(root:, base:, changes:).plan(report_dir:, specs:, passthrough:)
  end

  sig { params(json: String, prefix: String).returns(Verdict) }
  def self.verdict(json, prefix: "")
    data = JSON.parse(json)
    mutants = ->(key) { data.fetch(key).map { Mutant.from_report(it, prefix) } }
    Verdict.new(
      survivors: mutants.call("survivors"),
      uncovered: mutants.call("no_coverage"),
      unscored: data.fetch("no_verdict")
        .map { Unscored.from_report(it, prefix) },
      unplaceable: mutants.call("unplaceable"),
      ran_at_load: mutants.call("ran_at_load")
    )
  end

  sig { params(root: String, base: String, changes: Changes).void }
  def initialize(root:, base:, changes:)
    @root = root
    @base = base
    @changes = changes
  end

  sig do
    params(
      report_dir: String,
      specs: T::Array[String],
      passthrough: T::Array[String]
    ).returns(T::Array[T.any(Run, Skip)])
  end
  def plan(report_dir:, specs:, passthrough:)
    cli_specs, app_specs = specs.partition { it.start_with?("#{CLI}/") }
    library_specs, script_specs = cli_specs.partition do
      it.start_with?("#{CLI}/#{LIBRARY_SPECS}/")
    end
    steps = [
      app_step(File.join(report_dir, "app.json"), app_specs, passthrough),
      cli_step(File.join(report_dir, "cli.json"), script_specs, passthrough),
      library_step(File.join(report_dir, "cli-lib.json"), library_specs,
        passthrough)
    ].compact
    return steps unless steps.empty?

    [Skip.new(message: "Nothing to mutate: no Ruby changed under " \
      "#{SOURCE}/, #{SCRIPTS}/ or #{LIBRARY}/ since #{@base}.",
      success: true)]
  end

  private

  sig do
    params(
      report: String,
      specs: T::Array[String],
      passthrough: T::Array[String]
    ).returns(T.nilable(T.any(Run, Skip)))
  end
  def app_step(report, specs, passthrough)
    return if changed_sources.empty?

    tests = specs.empty? ? default_specs : specs
    if tests.empty?
      return Skip.new(message: "No specs to run. Name spec files: " \
        "bin/mutate spec/path/to_spec.rb", success: false)
    end

    argv = ["bundle", "exec", "mutineer", "run", SOURCE, "--since", merge_base]
    tests.each { argv.push("--test", it) }
    argv.push("--format", "json", "--output", report)
    argv.push("--daemon", "--jobs", APP_JOBS)
    argv.concat(passthrough)
    Run.new(source: SOURCE, chdir: @root, argv:, report:)
  end

  sig do
    params(
      report: String,
      specs: T::Array[String],
      passthrough: T::Array[String]
    ).returns(T.nilable(T.any(Run, Skip)))
  end
  def cli_step(report, specs, passthrough)
    return if changed_scripts.empty?

    tests = specs.map { it.delete_prefix("#{CLI}/") }
    if tests.empty?
      missing = changed_scripts.reject { File.file?(cli_path(script_spec(it))) }
      unless missing.empty?
        return Skip.new(message: "No spec for #{missing.join(", ")}. Add " \
          "#{missing.map { "#{CLI}/#{script_spec(it)}" }.join(", ")}.",
          success: false)
      end
      tests = changed_scripts.map { script_spec(it) }
    end

    argv = ["bundle", "exec", "mutineer", "run",
      *changed_scripts.map { it.delete_prefix("#{CLI}/") },
      "--since", merge_base]
    tests.each { argv.push("--test", it) }
    argv.push("--test-command", TEST_COMMAND,
      "--format", "json", "--output", report)
    argv.concat(passthrough)
    Run.new(source: SCRIPTS, chdir: cli_path("."), argv:, report:,
      prefix: "#{CLI}/")
  end

  sig do
    params(
      report: String,
      specs: T::Array[String],
      passthrough: T::Array[String]
    ).returns(T.nilable(Run))
  end
  def library_step(report, specs, passthrough)
    return if changed_library.empty?

    tests = specs.map { it.delete_prefix("#{CLI}/") }
    tests = [LIBRARY_SPECS] if tests.empty?
    argv = ["bundle", "exec", "mutineer", "run",
      *changed_library.map { it.delete_prefix("#{CLI}/") },
      "--since", merge_base]
    tests.each { argv.push("--test", it) }
    argv.push("--boot", LIBRARY_BOOT, "--format", "json", "--output", report)
    argv.concat(passthrough)
    Run.new(source: LIBRARY, chdir: cli_path("."), argv:, report:,
      prefix: "#{CLI}/")
  end

  sig { returns(T::Array[String]) }
  def changed_library
    @changed_library ||= T.let(
      changed_files.select do |path|
        path.start_with?("#{LIBRARY}/") && path.end_with?(".rb")
      end.sort,
      T.nilable(T::Array[String])
    )
  end

  sig { returns(T::Array[String]) }
  def changed_scripts
    @changed_scripts ||= T.let(
      changed_files.select do |path|
        File.dirname(path) == SCRIPTS && ruby_script?(path)
      end.sort,
      T.nilable(T::Array[String])
    )
  end

  sig { params(path: String).returns(T::Boolean) }
  def ruby_script?(path)
    line = File.open(File.join(@root, path), &:gets).to_s
    line.start_with?("#!") && line.include?("ruby")
  end

  sig { params(script: String).returns(String) }
  def script_spec(script)
    "spec/bin/#{File.basename(script).tr("-", "_")}_spec.rb"
  end

  sig { params(path: String).returns(String) }
  def cli_path(path)
    File.expand_path(path, File.join(@root, CLI))
  end

  sig { returns(T::Array[String]) }
  def default_specs
    candidates = changed_specs + changed_sources.flat_map { paired_specs(it) }
    candidates.uniq.select { File.file?(File.join(@root, it)) }.sort
  end

  sig { returns(T::Array[String]) }
  def changed_specs
    changed_files.select do |path|
      path.start_with?("spec/") && path.end_with?("_spec.rb") &&
        !path.start_with?("spec/system/")
    end
  end

  sig { returns(T::Array[String]) }
  def changed_sources
    @changed_sources ||= T.let(
      changed_files.select do |path|
        path.start_with?("#{SOURCE}/") && path.end_with?(".rb")
      end,
      T.nilable(T::Array[String])
    )
  end

  sig { params(source: String).returns(T::Array[String]) }
  def paired_specs(source)
    relative = source.delete_prefix("#{SOURCE}/").delete_suffix(".rb")
    pairs = ["spec/#{relative}_spec.rb"]
    controller = relative.delete_prefix("controllers/")
    if controller != relative && controller.end_with?("_controller")
      name = controller.delete_suffix("_controller")
      pairs.push("spec/requests/#{name}_spec.rb",
        "spec/requests/#{controller}_spec.rb")
    end
    pairs
  end

  sig { returns(T::Array[String]) }
  def changed_files
    @changes.files
  end

  sig { returns(String) }
  def merge_base
    @changes.merge_base
  end
end

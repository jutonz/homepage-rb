module Hprb
  module LinearImport
    class Command
      NEEDED_VERSION = "0.11.1"
      USAGE = "Usage: import-linear --team KEY --project KEY [--dry-run]"
      HELP = <<~TEXT
        #{USAGE}

        Copy every issue of a Linear team into a homepage-rb Project, with
        its comments, labels, parent, issue links and pull request. Each
        Issue keeps its Linear number, so HPRB-57 in Linear becomes P-57.
        A run that stops partway is safe to start again.

        Options:
          --team KEY      Linear team key, such as HPRB
          --project KEY   Project key in the app (any letter case)
          --dry-run       Do a dry run: read everything and write
                          nothing. Print the planned work and a summary,
                          and report conflicts and fields over a limit as
                          a real run does.
          -h, --help      Print this help

        Both the linear and the hprb command must be on the PATH, and
        hprb must be version #{NEEDED_VERSION} or later.

        Set up a dedicated API token first. Create a token named
        linear-import in the app at Settings > API > Tokens, then run with
        HPRB_API_TOKEN=<token> or log in with hprb login. Each imported
        Comment shows "via linear-import", so the import is easy to tell
        apart from your own comments.

        Exit status: 0 on success, 1 when the run stops, 2 for a usage
        error.
      TEXT

      UsageError = Class.new(StandardError)

      def initialize(out, err, runner: Runner.new)
        @out = out
        @err = err
        @runner = runner
      end

      def run(argv)
        return help if (argv & %w[-h --help]).any?
        execute(parse(argv))
      rescue UsageError => error
        @err.puts("import-linear: #{error.message}")
        @err.puts(USAGE)
        2
      rescue Failure => error
        @err.puts("import-linear: #{error.message}")
        1
      rescue SignalException
        @err.puts("import-linear: interrupted")
        1
      end

      private

      def help
        @out.print(HELP)
        0
      end

      def parse(argv)
        options = {dry_run: false}
        parser = OptionParser.new
        parser.on("--team KEY") { options[:team] = it }
        parser.on("--project KEY") { options[:project] = it }
        parser.on("--dry-run") { options[:dry_run] = true }
        rest = parser.parse(argv)
        if rest.any?
          raise(UsageError.new("unexpected argument #{rest.first}"))
        end
        %i[team project].each do |name|
          next if options.key?(name)
          raise(UsageError.new("missing --#{name}"))
        end
        options
      rescue OptionParser::ParseError => error
        raise(UsageError.new(error.message))
      end

      def execute(options)
        check_version
        issues = LinearTeam.fetch(@runner, options.fetch(:team))
        team = issues.first&.then { Backlink.team_of(it.identifier) } # mutineer:disable-line collection_method -- every issue of a team has the team key
        key = AppProject.resolve_key(@runner, options.fetch(:project))
        app = AppProject.fetch(@runner, key, team:, issues:)
        plan = Plan.build(team:, issues:, app:)
        return stop(plan) if plan.stop?
        plan.warnings.each { @err.puts("import-linear: warning: #{it}") }
        if options.fetch(:dry_run)
          plan.lines.each { @out.puts(it) }
          @out.puts("Dry run: nothing was written.")
        else
          Importer.new(@runner, project: key).run(plan.actions)
        end
        plan.summary_lines.each { @out.puts(it) }
        0
      end

      def stop(plan)
        (plan.conflicts + plan.offenders).each do
          @err.puts("import-linear: #{it}")
        end
        1
      end

      def check_version
        found = @runner.json("hprb", "--json", "--version").fetch("version")
        return unless (numbers(found) <=> numbers(NEEDED_VERSION)).negative?
        raise(Failure.new(
          "hprb #{found} is too old; " \
          "this command needs #{NEEDED_VERSION} or later"
        ))
      end

      def numbers(version)
        version.split(".").map(&:to_i)
      end
    end
  end
end

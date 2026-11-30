require "io/console"
require "json"
require "optparse"
require_relative "error"
require_relative "version"
require_relative "settings"
require_relative "config_file"
require_relative "client"
require_relative "trust_store"

module Hprb
  class CLI
    USAGE = "usage: hprb [--json] [--version] <command> [options]\n" \
      "commands: login, whoami"

    def initialize(env, stdin, stdout, stderr)
      @env = env
      @stdin = stdin
      @stdout = stdout
      @stderr = stderr
      @json = false
    end

    def run(argv)
      args = argv.dup
      command = parse_global(args)
      return 0 if command == "--version" || command == "--help"
      TrustStore.prepare(@env)
      dispatch(command, args)
      0
    rescue Error => error
      @stderr.puts("hprb: #{error.message}")
      error.status
    rescue OptionParser::ParseError => error
      @stderr.puts("hprb: #{error.message}")
      2
    end

    private

    def parse_global(args)
      version = false
      help = false
      parser = OptionParser.new
      parser.on("--json") { @json = true }
      parser.on("--version") { version = true }
      parser.on("-h", "--help") { help = true }
      parser.order!(args)
      if help
        @stdout.puts(USAGE)
        return "--help"
      end
      if version
        print_version
        return "--version"
      end
      command = args.shift
      raise(UsageError.new(USAGE)) if command.nil?
      command
    end

    def dispatch(command, args)
      case command
      when "login" then login(args)
      when "whoami" then whoami(args)
      else raise(UsageError.new("unknown command: #{command}"))
      end
    end

    def print_version
      if @json
        @stdout.puts(JSON.generate({"version" => VERSION}))
      else
        @stdout.puts("hprb #{VERSION}")
      end
    end

    def login(args)
      url_flag = nil
      parser = OptionParser.new
      parser.on("--json") { @json = true }
      parser.on("--url URL") { |value| url_flag = value }
      parser.parse!(args)
      reject_extra(args)
      Client.parse_base(url_flag) unless url_flag.to_s.empty?
      file = config_file
      settings = Settings.resolve(@env, file.read, url_flag)
      Client.parse_base(settings.url)
      token = read_token
      user = Client.new(settings.url, token).get("/api/current_user")
      file.write(settings.url, token)
      report_user(settings.url, user)
    end

    def whoami(args)
      parser = OptionParser.new
      parser.on("--json") { @json = true }
      parser.parse!(args)
      reject_extra(args)
      settings = Settings.resolve(@env, config_file.read)
      token = settings.api_token
      raise(Error.new("not logged in; run hprb login")) if token.nil?
      user = Client.new(settings.url, token).get("/api/current_user")
      report_user(settings.url, user)
    end

    def reject_extra(args)
      return if args.empty?
      raise(UsageError.new("unexpected argument: #{args.first}"))
    end

    def config_file
      ConfigFile.new(ConfigFile.default_path(@env))
    end

    def read_token
      line = if @stdin.tty?
        @stderr.print("API token: ")
        value = @stdin.noecho { |io| io.gets }
        @stderr.puts("")
        value
      else
        @stdin.gets
      end
      token = line.to_s.strip
      raise(Error.new("no API token given")) if token.empty?
      token
    end

    def report_user(url, user)
      if @json
        @stdout.puts(JSON.generate({"url" => url, "user" => {
          "id" => user["id"], "email" => user["email"]
        }}))
      else
        @stdout.puts("Logged in to #{url} as #{user["email"]}")
      end
    end
  end
end

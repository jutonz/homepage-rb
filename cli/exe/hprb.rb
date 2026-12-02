require_relative "../lib/hprb/cli"

exit(Hprb::CLI.new(ENV, $stdin, $stdout, $stderr).run(ARGV))

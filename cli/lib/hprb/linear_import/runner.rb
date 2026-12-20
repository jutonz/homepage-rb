module Hprb
  module LinearImport
    Failure = Class.new(StandardError)

    class Runner
      def json(*argv)
        output, error, status = capture(argv)
        unless status.success?
          raise(Failure.new("#{argv.first} failed: #{error.strip}"))
        end
        JSON.parse(output)
      rescue Errno::ENOENT
        raise(Failure.new("#{argv.first} is not on the PATH"))
      rescue JSON::ParserError
        raise(Failure.new("#{argv.first} printed output that is not JSON"))
      end

      private

      # Open3.capture3 starts reader threads that print an IOError trace
      # when a signal ends the run while the child still writes.
      def capture(argv)
        Open3.popen3(*argv) do |stdin, stdout, stderr, waiter|
          stdin.close
          readers = [stdout, stderr].map do |stream|
            Thread.new do
              Thread.current.report_on_exception = false
              stream.read
            end
          end
          [*readers.map(&:value), waiter.value]
        ensure
          terminate(waiter)
        end
      end

      def terminate(waiter)
        Process.kill("TERM", waiter.pid) if waiter.alive?
      rescue Errno::ESRCH
      end
    end
  end
end

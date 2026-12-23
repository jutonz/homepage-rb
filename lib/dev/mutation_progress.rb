# typed: strict

require "fileutils"
require "io/wait"
require "json"
require "sorbet-runtime"
require "stringio"

class MutationProgress
  extend T::Sig

  COUNT = %r{\A\[mutineer\] (\d+)/(\d+) mutants }

  sig do
    params(
      path: String,
      title: String,
      steps: Integer,
      clock: T.proc.returns(Float)
    ).void
  end
  def initialize(path:, title:, steps:, clock: -> { Time.now.to_f })
    @path = path
    @title = title
    @steps = steps
    @clock = clock
    @started_at = T.let(clock.call, Float)
    @detail = T.let("", String)
    @step_started_at = T.let(@started_at, Float)
    @done = T.let(0, Integer)
    @total = T.let(0, Integer)
    @state = T.let("running", String)
  end

  sig { params(index: Integer, source: String).void }
  def start(index, source)
    @detail = "#{source}/ · step #{index}/#{@steps}"
    @step_started_at = @clock.call
    @done = 0
    @total = 0
    write
  end

  sig do
    params(
      io: IO,
      echo: T.any(IO, StringIO),
      heartbeat: T.any(Float, Integer)
    ).void
  end
  def follow(io, echo: $stderr, heartbeat: 20)
    loop do
      next write unless io.wait_readable(heartbeat)

      line = io.gets
      break unless line

      echo.write(line)
      count = COUNT.match(line)
      next unless count

      @done = Integer(count[1])
      @total = Integer(count[2])
      write
    end
  end

  sig { params(passed: T::Boolean).void }
  def finish(passed:)
    @state = passed ? "done" : "failed"
    write
  end

  private

  sig { void }
  def write
    job = {title: @title, done: @done, total: @total, detail: @detail,
           state: @state, startedAt: @started_at}
    eta = eta_seconds
    job[:etaSeconds] = eta if eta
    FileUtils.mkdir_p(File.dirname(@path))
    # The task-progress mod reads every *.json file in the folder each poll
    # and drops one it cannot parse. Write a name it ignores, then rename.
    staged = "#{@path}.tmp"
    File.write(staged, JSON.generate(job))
    File.rename(staged, @path)
  rescue SystemCallError
    nil
  end

  sig { returns(T.nilable(Integer)) }
  def eta_seconds
    return if @done.zero? || @state != "running"

    ((@clock.call - @step_started_at) / @done * (@total - @done)).round
  end
end

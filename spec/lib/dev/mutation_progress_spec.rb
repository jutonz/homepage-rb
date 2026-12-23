require "json"
require "tmpdir"
require_relative "../../../lib/dev/mutation_progress"

RSpec.describe MutationProgress do
  def with_progress(steps: 2, now: 1_000.0)
    Dir.mktmpdir do |dir|
      clock = [now]
      path = File.join(dir, "state", "mutate-app.json")
      progress = MutationProgress.new(path:, title: "bin/mutate app",
        steps:, clock: -> { clock.first })
      yield(progress, path, clock)
    end
  end

  def job(path)
    JSON.parse(File.read(path))
  end

  def wait_until(seconds: 2)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + seconds
    until yield
      if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        raise("timed out")
      end
      sleep(0.005)
    end
  end

  describe "#start" do
    it "writes a running job for the step with no mutant count yet" do
      with_progress(steps: 3) do |progress, path|
        progress.start(1, "app")

        expect(job(path)).to eq(
          "title" => "bin/mutate app",
          "done" => 0,
          "total" => 0,
          "detail" => "app/ · step 1/3",
          "state" => "running",
          "startedAt" => 1_000.0
        )
      end
    end

    it "keeps going when it cannot write the job file" do
      Dir.mktmpdir do |dir|
        File.write(File.join(dir, "taken"), "")
        path = File.join(dir, "taken", "mutate-app.json")
        progress = MutationProgress.new(path:, title: "bin/mutate app",
          steps: 1)

        expect { progress.start(1, "app") }.not_to raise_error
      end
    end
  end

  describe "#follow" do
    it "records mutineer's mutant count and estimates the step's end" do
      with_progress do |progress, path, clock|
        progress.start(1, "app")
        clock[0] = 1_060.0
        reader, writer = IO.pipe
        writer.write("[mutineer] 10/40 mutants (25%)\n")
        writer.close

        progress.follow(reader, echo: StringIO.new)

        expect(job(path)).to include(
          "done" => 10, "total" => 40, "etaSeconds" => 180
        )
      end
    end

    it "rewrites the job while mutineer is quiet" do
      with_progress do |progress, path, clock|
        progress.start(1, "app")
        clock[0] = 1_060.0
        reader, writer = IO.pipe
        feeder = Thread.new do
          writer.write("[mutineer] 10/40 mutants (25%)\n")
          wait_until { job(path)["etaSeconds"] == 180 }
          clock[0] = 1_090.0
          wait_until { job(path)["etaSeconds"] == 270 }
          writer.close
        end

        progress.follow(reader, echo: StringIO.new, heartbeat: 0.01)

        feeder.join
        expect(job(path)).to include("done" => 10, "etaSeconds" => 270)
      end
    end

    it "passes every line through to the echo stream" do
      with_progress do |progress|
        progress.start(1, "app")
        echo = StringIO.new
        reader, writer = IO.pipe
        writer.write("booting\n[mutineer] 1/2 mutants (50%)\n")
        writer.close

        progress.follow(reader, echo:)

        expect(echo.string)
          .to eq("booting\n[mutineer] 1/2 mutants (50%)\n")
      end
    end
  end

  describe "#finish" do
    it "marks a passing run done and drops the estimate" do
      with_progress do |progress, path|
        progress.start(1, "app")
        reader, writer = IO.pipe
        writer.write("[mutineer] 4/8 mutants (50%)\n")
        writer.close
        progress.follow(reader, echo: StringIO.new)

        progress.finish(passed: true)

        expect(job(path)).to include("state" => "done", "done" => 4)
        expect(job(path)).not_to have_key("etaSeconds")
      end
    end

    it "marks a failing run failed" do
      with_progress do |progress, path|
        progress.start(1, "app")

        progress.finish(passed: false)

        expect(job(path)).to include("state" => "failed")
      end
    end
  end
end

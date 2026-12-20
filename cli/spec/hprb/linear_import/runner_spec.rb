require "timeout"
require_relative "../../support/fake_import_clis"

RSpec.describe Hprb::LinearImport::Runner do
  def run_ruby(code, *args)
    described_class.new.json("ruby", "-e", code, "--", *args)
  end

  def run_sh(script)
    described_class.new.json("sh", "-c", script)
  end

  it "returns the parsed JSON of a command" do
    result = run_sh(%q(printf '{"a":[1,2]}'))

    expect(result).to eq({"a" => [1, 2]})
  end

  it "passes each argument to the command without a shell" do
    args = ["a b", "$HOME", "'q'", "-x", "$(echo hi)"]

    result = run_ruby("require(%q(json)); puts(JSON.generate(ARGV))", *args)

    expect(result).to eq(args)
  end

  it "raises with the command and its message on a non-zero exit" do
    script = 'echo "boom here" >&2; exit 3'

    expect { run_sh(script) }.to raise_error(
      Hprb::LinearImport::Failure, "sh failed: boom here"
    )
  end

  it "raises on output that is not JSON" do
    expect { run_sh("echo not json") }.to raise_error(
      Hprb::LinearImport::Failure, "sh printed output that is not JSON"
    )
  end

  it "raises when the command is not on the PATH" do
    runner = described_class.new

    expect { runner.json("no-such-import-linear-cli", "arg") }.to raise_error(
      Hprb::LinearImport::Failure,
      "no-such-import-linear-cli is not on the PATH"
    )
  end

  it "closes the standard input of the command" do
    result = Timeout.timeout(2) do
      run_sh(%q(printf '"%s"' "$(cat)"))
    end

    expect(result).to eq("")
  end

  it "prints no thread trace when a signal ends the run" do
    runner = described_class.new
    original = Thread.report_on_exception
    Thread.report_on_exception = true
    worker = Thread.new do
      Thread.current.report_on_exception = false
      runner.json("ruby", "-e", "sleep(0.3)")
    end
    sleep(0.1)

    expect {
      worker.raise(Interrupt)
      worker.join
    }.to raise_error(Interrupt).and output("").to_stderr
  ensure
    Thread.report_on_exception = original
  end

  def start_sleeping_child(pid_file)
    worker = Thread.new do
      Thread.current.report_on_exception = false
      described_class.new.json(
        "sh", "-c", "echo $$ > #{pid_file}; exec sleep 60"
      )
    end
    Timeout.timeout(5) do
      sleep(0.01) until File.exist?(pid_file) && !File.zero?(pid_file)
    end
    [worker, Integer(File.read(pid_file))]
  end

  def process_running?(pid)
    Process.kill(0, pid)
    true
  rescue Errno::ESRCH
    false
  end

  it "stops the child when an Interrupt unwinds the run" do
    pid_file = File.join(Dir.mktmpdir, "pid")
    worker, pid = start_sleeping_child(pid_file)

    expect {
      worker.raise(Interrupt)
      Timeout.timeout(5) { worker.join }
    }.to raise_error(Interrupt)

    expect(process_running?(pid)).to be(false)
  end

  it "stops the child when another exception unwinds the run" do
    pid_file = File.join(Dir.mktmpdir, "pid")
    worker, pid = start_sleeping_child(pid_file)

    expect {
      worker.raise(ArgumentError, "unwound")
      Timeout.timeout(5) { worker.join }
    }.to raise_error(ArgumentError, "unwound")

    expect(process_running?(pid)).to be(false)
  end

  it "raises the original error when the child exits before the signal" do
    pid_file = File.join(Dir.mktmpdir, "pid")
    worker, pid = start_sleeping_child(pid_file)
    allow(Process).to receive(:kill).and_wrap_original do |original, *args|
      original.call(*args)
      raise(Errno::ESRCH)
    end

    expect {
      worker.raise(ArgumentError, "unwound")
      Timeout.timeout(5) { worker.join }
    }.to raise_error(ArgumentError, "unwound")

    expect(process_running?(pid)).to be(false)
  end

  it "sends no signal when the command finishes normally" do
    allow(Process).to receive(:kill)

    run_sh("printf '{}'")

    expect(Process).not_to have_received(:kill)
  end
end

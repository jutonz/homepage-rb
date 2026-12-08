require "fileutils"
require "open3"
require "tmpdir"

RSpec.describe "cli/bin/install-spinel" do
  def script
    File.expand_path("../../bin/install-spinel", __dir__)
  end

  def pin
    File.read(File.expand_path("../../.spinel-version", __dir__)).strip
  end

  def shim(dir, name)
    path = File.join(dir, "shims", name)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, "#!/bin/sh\necho \"#{name} $*\" >> \"$CALL_LOG\"\n")
    File.chmod(0o755, path)
  end

  def install(dir, *args)
    %w[git make].each { |name| shim(dir, name) }
    env = {
      "PATH" => "#{File.join(dir, "shims")}:#{ENV.fetch("PATH")}",
      "CALL_LOG" => File.join(dir, "calls.log")
    }
    out, err, status = Open3.capture3(env, script, *args, chdir: dir)
    log = env["CALL_LOG"]
    [status.exitstatus, out + err, File.exist?(log) ? File.readlines(log) : []]
  end

  def install_copy(dir, pin_name:)
    FileUtils.mkdir_p(File.join(dir, "bin"))
    copy = File.join(dir, "bin", "install-spinel")
    FileUtils.cp(script, copy)
    File.write(File.join(dir, pin_name), "abc\n") if pin_name
    %w[git make].each { |name| shim(dir, name) }
    env = {
      "PATH" => "#{File.join(dir, "shims")}:#{ENV.fetch("PATH")}",
      "CALL_LOG" => File.join(dir, "calls.log")
    }
    out, err, status = Open3.capture3(env, copy, File.join(dir, "out"))
    log = env["CALL_LOG"]
    [status.exitstatus, out + err, File.exist?(log) ? File.readlines(log) : []]
  end

  def installed_prefix(calls)
    calls.last[/PREFIX=(\S+)/, 1]
  end

  it "checks out the pinned Spinel release, installs to an absolute prefix" do
    Dir.mktmpdir do |dir|
      prefix = File.join(dir, "out")

      status, _output, calls = install(dir, prefix)

      commands = calls.map { |call| call.split.first(2) }
      expect([status, installed_prefix(calls), commands]).to eq([
        0, prefix,
        [["git", "clone"], ["git", "-C"], ["make", "deps"], ["make", "-j8"],
          ["make", "install"]]
      ])
      expect(calls[1]).to end_with("checkout #{pin}\n")
    end
  end

  it "pins a dated Spinel release, not a branch or a commit" do
    expect(pin).to match(/\A\d{4}\.\d{2}\.\d{2}\z/)
  end

  it "turns a relative prefix into one under the current directory" do
    Dir.mktmpdir do |dir|
      real = File.realpath(dir)

      _status, _output, calls = install(dir, "rel/spinel")

      expect(installed_prefix(calls)).to eq("#{real}/rel/spinel")
    end
  end

  it "exits non-zero with the usage line when no prefix is given" do
    Dir.mktmpdir do |dir|
      status, output, calls = install(dir)

      expect([status.zero?, output.include?("usage: install-spinel PREFIX"),
        calls]).to eq([false, true, []])
    end
  end

  it "installs from a copy that has a .spinel-version file" do
    Dir.mktmpdir do |dir|
      status, _output, calls = install_copy(dir, pin_name: ".spinel-version")

      expect([status, calls.size]).to eq([0, 5])
      expect(calls[1]).to end_with("checkout abc\n")
    end
  end

  it "stops before any clone or build when there is no pin file" do
    Dir.mktmpdir do |dir|
      status, output, calls = install_copy(dir, pin_name: nil)

      expect([status.zero?, output.include?(".spinel-version"), calls])
        .to eq([false, true, []])
    end
  end

  it "does not take a file under the old pin name as a pin" do
    Dir.mktmpdir do |dir|
      status, output, calls =
        install_copy(dir, pin_name: ".spinel-commit")

      expect([status.zero?, output.include?(".spinel-version"), calls])
        .to eq([false, true, []])
    end
  end
end

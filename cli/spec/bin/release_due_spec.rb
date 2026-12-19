require "fileutils"
require "tmpdir"
require_relative "../support/unbundled_process"

RSpec.describe "cli/bin/release-due" do
  include UnbundledProcess

  def script
    File.expand_path("../../bin/release-due", __dir__)
  end

  def self.shim(dir, name, body)
    path = File.join(dir, name)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, "#!/bin/sh\n#{body}\n")
    File.chmod(0o755, path)
  end

  def self.shims
    @shims ||= Dir.mktmpdir.tap do |dir|
      shim(dir, "shims/git", "echo \"$*\" > \"$GIT_ARGS\"\neval \"$GIT_BODY\"")
      shim(dir, "hprb", "eval \"$HPRB_BODY\"")
      at_exit { FileUtils.remove_entry(dir) }
    end
  end

  def binary_path
    File.join(self.class.shims, "hprb")
  end

  def default_body(version)
    <<~SH
      case "$*" in
        "--json --version") echo '{"version":"#{version}"}' ;;
        *) exit 3 ;;
      esac
    SH
  end

  def check(dir, version: "0.4.0", git: "exit 2", binary_body: nil,
    args: nil)
    env = {
      "PATH" => unbundled_path(File.join(self.class.shims, "shims")),
      "GIT_ARGS" => File.join(dir, "git-args"),
      "GIT_BODY" => git,
      "HPRB_BODY" => binary_body || default_body(version)
    }
    capture_unbundled(env, script, *(args || [binary_path, "origin"]))
  end

  it "reports a release as due when the remote has no release tag" do
    Dir.mktmpdir do |dir|
      out, err, status = check(dir)

      expect([out, err, status.exitstatus,
        File.read(File.join(dir, "git-args"))]).to eq([
          "version=0.4.0\ntag=cli-v0.4.0\ndue=true\n", "", 0,
          "ls-remote --exit-code --tags origin refs/tags/cli-v0.4.0\n"
        ])
    end
  end

  it "reports a release as not due when the remote has the tag" do
    Dir.mktmpdir do |dir|
      out, err, status = check(dir,
        git: "printf 'abc\\trefs/tags/cli-v0.4.0\\n'")

      expect([out, err, status.exitstatus])
        .to eq(["version=0.4.0\ntag=cli-v0.4.0\ndue=false\n", "", 0])
    end
  end

  it "reports a release as due when only a similar tag exists" do
    Dir.mktmpdir do |dir|
      out, _err, status = check(dir,
        git: "printf 'abc\\trefs/tags/x/refs/tags/cli-v0.4.0\\n'")

      expect([out, status.exitstatus])
        .to eq(["version=0.4.0\ntag=cli-v0.4.0\ndue=true\n", 0])
    end
  end

  it "finds the tag among similar tags" do
    Dir.mktmpdir do |dir|
      out, _err, status = check(dir, git: "printf '%s\\n' " \
        "'a\trefs/tags/x/refs/tags/cli-v0.4.0' " \
        "'b\trefs/tags/cli-v0.4.0'")

      expect([out, status.exitstatus])
        .to eq(["version=0.4.0\ntag=cli-v0.4.0\ndue=false\n", 0])
    end
  end

  it "fails when git cannot list the tags" do
    Dir.mktmpdir do |dir|
      out, err, status = check(dir,
        git: "echo 'fatal: no remote' >&2; exit 128")

      expect([out, err, status.exitstatus]).to eq([
        "", "release-due: cannot list the release tags: fatal: no remote\n", 1
      ])
    end
  end

  it "reports a release as due when only another version has a tag" do
    Dir.mktmpdir do |dir|
      out, _err, status = check(dir, version: "0.4.1",
        git: "printf 'abc\\trefs/tags/cli-v0.4.0\\n'")

      expect([out, status.exitstatus])
        .to eq(["version=0.4.1\ntag=cli-v0.4.1\ndue=true\n", 0])
    end
  end

  it "fails on a binary that does not exist" do
    Dir.mktmpdir do |dir|
      missing = File.join(dir, "missing")

      out, err, status = check(dir, args: [missing, "origin"])

      expect([out, err, status.exitstatus]).to eq([
        "", "release-due: cannot read the version of #{missing}\n", 1
      ])
    end
  end

  [1, 3].each do |code|
    it "fails when git exits with #{code}" do
      Dir.mktmpdir do |dir|
        out, err, status = check(dir,
          git: "echo 'fatal: x' >&2; exit #{code}")

        expect([out, err, status.exitstatus]).to eq([
          "", "release-due: cannot list the release tags: fatal: x\n", 1
        ])
      end
    end
  end

  broken_binaries = {
    "exits non-zero" => "exit 1",
    "prints a version and exits non-zero" =>
      "echo '{\"version\":\"0.4.0\"}'; exit 1",
    "prints text that is not JSON" => "echo 'hprb 0.1.0'",
    "prints JSON without a version key" => "echo '{\"name\":\"hprb\"}'",
    "prints JSON that is not an object" => "echo '[]'"
  }
  broken_binaries.each do |description, body|
    it "fails on a binary that #{description}" do
      Dir.mktmpdir do |dir|
        out, err, status = check(dir, binary_body: body)

        expect([out, err, status.exitstatus]).to eq([
          "", "release-due: cannot read the version of #{binary_path}\n", 1
        ])
      end
    end
  end

  [[], ["hprb"], ["hprb", "origin", "extra"]].each do |args|
    it "rejects the arguments #{args.inspect}" do
      out, err, status = capture_unbundled({}, script, *args)

      expect([out, err, status.exitstatus]).to eq([
        "", "release-due: usage: release-due BINARY REMOTE\n", 1
      ])
    end
  end
end

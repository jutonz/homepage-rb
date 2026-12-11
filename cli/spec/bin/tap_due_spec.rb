require "tmpdir"
require_relative "../support/unbundled_process"

RSpec.describe "cli/bin/tap-due" do
  include UnbundledProcess

  def script
    File.expand_path("../../bin/tap-due", __dir__)
  end

  def formula(dir, text)
    path = File.join(dir, "hprb.rb")
    File.write(path, text)
    path
  end

  it "reports an update as due when the versions differ" do
    Dir.mktmpdir do |dir|
      path = formula(dir, "class Hprb\n  version \"0.2.0\"\nend\n")

      out, err, status = capture_unbundled({}, script, path, "0.4.0")

      expect([out, err, status.exitstatus]).to eq(["due=true\n", "", 0])
    end
  end

  it "reports no update when the versions are equal" do
    Dir.mktmpdir do |dir|
      path = formula(dir, "class Hprb\n  version \"0.4.0\"\nend\n")

      out, err, status = capture_unbundled({}, script, path, "0.4.0")

      expect([out, err, status.exitstatus]).to eq(["due=false\n", "", 0])
    end
  end

  it "fails when it cannot read the formula" do
    Dir.mktmpdir do |dir|
      path = File.join(dir, "missing.rb")

      out, err, status = capture_unbundled({}, script, path, "0.4.0")

      expect([out, err, status.exitstatus]).to eq([
        "", "tap-due: cannot read the tap formula #{path}\n", 1
      ])
    end
  end

  it "fails when the formula has no version line" do
    Dir.mktmpdir do |dir|
      path = formula(dir, "class Hprb\n  url \"version \\\"0.4.0\\\"\"\nend\n")

      out, err, status = capture_unbundled({}, script, path, "0.4.0")

      expect([out, err, status.exitstatus]).to eq([
        "", "tap-due: the tap formula #{path} has no version line\n", 1
      ])
    end
  end

  [
    ["the only version line is a comment",
      "class Hprb\n  # version \"0.4.0\"\nend\n"],
    ["the version is empty", "class Hprb\n  version \"\"\nend\n"]
  ].each do |description, text|
    it "fails when #{description}" do
      Dir.mktmpdir do |dir|
        path = formula(dir, text)

        out, err, status = capture_unbundled({}, script, path, "0.4.0")

        expect([out, err, status.exitstatus]).to eq([
          "", "tap-due: the tap formula #{path} has no version line\n", 1
        ])
      end
    end
  end

  [[], ["hprb.rb"], ["hprb.rb", "0.4.0", "extra"]].each do |args|
    it "rejects the arguments #{args.inspect}" do
      out, err, status = capture_unbundled({}, script, *args)

      expect([out, err, status.exitstatus])
        .to eq(["", "tap-due: usage: tap-due FORMULA VERSION\n", 1])
    end
  end
end

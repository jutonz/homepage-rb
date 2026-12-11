require "fileutils"
require "open3"
require "tmpdir"
require_relative "../support/unbundled_process"

RSpec.describe "cli/bin/package-release" do
  include UnbundledProcess

  def script
    File.expand_path("../../bin/package-release", __dir__)
  end

  def shim(dir, name, body)
    path = File.join(dir, name)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, "#!/bin/sh\n#{body}\n")
    File.chmod(0o755, path)
    path
  end

  def package(
    dir, tag, archs: "arm64", version: "0.1.0", args: nil, out: "out",
    binary_body: nil, lipo_body: nil
  )
    shim(dir, "shims/lipo", lipo_body || "echo '#{archs}'")
    binary = shim(dir, "hprb", binary_body || <<~SH)
      case "$*" in
        "--json --version") echo '{"version":"#{version}"}' ;;
        *) exit 3 ;;
      esac
    SH
    out_dir = File.join(dir, out)
    env = {"PATH" => unbundled_path(File.join(dir, "shims"))}
    args ||= [tag, binary, out_dir]
    capture_unbundled(env, script, *args)
  end

  def read_formula(dir)
    File.read(File.join(dir, "out", "hprb.rb"))
  end

  it "writes the tarball, its checksum and the formula" do
    Dir.mktmpdir do |dir|
      out, err, status = package(dir, "cli-v0.1.0")

      out_dir = File.join(dir, "out")
      asset = "hprb-0.1.0-darwin-arm64.tar.gz"
      listing, = Open3.capture2("tar", "-tzvf", File.join(out_dir, asset))
      sha, = Open3.capture2("shasum", "-a", "256", File.join(out_dir, asset))
      checksum = File.read(File.join(out_dir, "#{asset}.sha256"))
      expect([out, err, status.exitstatus, Dir.children(out_dir).sort,
        listing.lines.size, listing.split.first, listing.split.last,
        checksum]).to eq([
          "", "", 0, ["hprb-0.1.0-darwin-arm64.tar.gz",
            "hprb-0.1.0-darwin-arm64.tar.gz.sha256", "hprb.rb"],
          1, "-rwxr-xr-x", "hprb", "#{sha.split.first}  #{asset}\n"
        ])
    end
  end

  it "packs the binary that it was given" do
    Dir.mktmpdir do |dir|
      package(dir, "cli-v0.1.0")

      extract = File.join(dir, "extract")
      FileUtils.mkdir_p(extract)
      tarball = File.join(dir, "out", "hprb-0.1.0-darwin-arm64.tar.gz")
      system("tar", "-xzf", tarball, "-C", extract, exception: true)
      expect(File.read(File.join(extract, "hprb"))).to eq(
        File.read(File.join(dir, "hprb"))
      )
    end
  end

  it "writes a formula for the release download" do
    Dir.mktmpdir do |dir|
      package(dir, "cli-v1.2.3", version: "1.2.3")

      sha = File.read(File.join(dir, "out",
        "hprb-1.2.3-darwin-arm64.tar.gz.sha256")).split.first
      url = "https://github.com/jutonz/homepage-rb/releases/download/" \
        "cli-v1.2.3/hprb-1.2.3-darwin-arm64.tar.gz"
      version_check = "assert_equal \"hprb \#{version}\\n\", " \
        "shell_output(\"\#{bin}/hprb --version\")"
      expect(read_formula(dir)).to eq(<<~RUBY)
        class Hprb < Formula
          desc "Command-line client for the homepage-rb API"
          homepage "https://github.com/jutonz/homepage-rb/tree/main/cli"
          url "#{url}"
          version "1.2.3"
          sha256 "#{sha}"

          depends_on arch: :arm64
          depends_on :macos

          def install
            bin.install "hprb"
          end

          test do
            #{version_check}
            assert_equal "hprb: not logged in; run hprb login\\n",
              shell_output("\#{bin}/hprb whoami 2>&1", 1)
          end
        end
      RUBY
    end
  end

  it "packages a tag with multi-digit numbers" do
    Dir.mktmpdir do |dir|
      out, err, status = package(dir, "cli-v10.20.30", version: "10.20.30")

      expect([out, err, status.exitstatus,
        Dir.children(File.join(dir, "out")).sort]).to eq([
          "", "", 0, ["hprb-10.20.30-darwin-arm64.tar.gz",
            "hprb-10.20.30-darwin-arm64.tar.gz.sha256", "hprb.rb"]
        ])
    end
  end

  it "creates a nested output folder" do
    Dir.mktmpdir do |dir|
      _out, _err, status = package(dir, "cli-v0.1.0", out: "a/b")

      expect([status.exitstatus, Dir.children(File.join(dir, "a", "b")).size])
        .to eq([0, 3])
    end
  end

  [
    ["cli-vfoo", "0.1.0"], ["cli-v1.2", "0.1.0"],
    ["cli-v1.2.3-rc1", "0.1.0"], ["v0.1.0", "0.1.0"],
    ["cli-v0.1.0\nfoo", "0.1.0"], ["xcli-v0.1.0", "0.1.0"],
    ["cli-v1x2.3", "1x2.3"], ["cli-v1.2x3", "1.2x3"]
  ].each do |tag, version|
    it "rejects tag #{tag.inspect}" do
      Dir.mktmpdir do |dir|
        out, err, status = package(dir, tag, version:)

        expect([out, err, status.exitstatus,
          File.exist?(File.join(dir, "out"))]).to eq([
            "", "package-release: tag must look like cli-v1.2.3: #{tag}\n",
            1, false
          ])
      end
    end
  end

  it "rejects a tag that differs from the binary version" do
    Dir.mktmpdir do |dir|
      out, err, status = package(dir, "cli-v0.2.0")

      expect([out, err, status.exitstatus,
        File.exist?(File.join(dir, "out"))]).to eq([
          "", "package-release: tag cli-v0.2.0 does not match " \
            "hprb --version: 0.1.0\n", 1, false
        ])
    end
  end

  it "rejects a binary that cannot print its version" do
    Dir.mktmpdir do |dir|
      shim(dir, "shims/lipo", "echo arm64")
      binary = shim(dir, "hprb", "exit 1")
      env = {"PATH" => unbundled_path(File.join(dir, "shims"))}

      _out, err, status = capture_unbundled(
        env, script, "cli-v0.1.0", binary, File.join(dir, "out")
      )

      expect([err, status.exitstatus, File.exist?(File.join(dir, "out"))])
        .to eq([
          "package-release: tag cli-v0.1.0 does not match " \
            "hprb --version: \n", 1, false
        ])
    end
  end

  it "rejects a binary that is not arm64" do
    Dir.mktmpdir do |dir|
      out, err, status = package(dir, "cli-v0.1.0", archs: "x86_64 arm64")

      expect([out, err, status.exitstatus,
        File.exist?(File.join(dir, "out"))]).to eq([
          "", "package-release: #{File.join(dir, "hprb")} is not an " \
            "arm64 binary: x86_64 arm64\n", 1, false
        ])
    end
  end

  it "rejects a binary that lipo cannot read" do
    Dir.mktmpdir do |dir|
      _out, err, status = package(dir, "cli-v0.1.0",
        lipo_body: "echo 'not a Mach-O' >&2; exit 1")

      expect([err, status.exitstatus, File.exist?(File.join(dir, "out"))])
        .to eq([
          "package-release: #{File.join(dir, "hprb")} is not an arm64 " \
            "binary: \n", 1, false
        ])
    end
  end

  it "rejects a binary when lipo fails after it prints" do
    Dir.mktmpdir do |dir|
      _out, err, status = package(dir, "cli-v0.1.0",
        lipo_body: "echo arm64; exit 1")

      expect([err, status.exitstatus]).to eq([
        "package-release: #{File.join(dir, "hprb")} is not an arm64 " \
          "binary: \n", 1
      ])
    end
  end

  it "stops when tar fails" do
    Dir.mktmpdir do |dir|
      shim(dir, "shims/tar", 'touch "$2"; exit 1')

      _out, _err, status = package(dir, "cli-v0.1.0")

      expect([status.success?,
        File.exist?(File.join(dir, "out", "hprb.rb"))]).to eq([false, false])
    end
  end

  [[], ["cli-v0.1.0", "hprb"], ["cli-v0.1.0", "hprb", "out", "extra"]]
    .each do |args|
    it "rejects the arguments #{args.inspect}" do
      Dir.mktmpdir do |dir|
        out, err, status = package(dir, nil, args:)

        expect([out, err, status.exitstatus,
          File.exist?(File.join(dir, "out"))]).to eq([
            "", "package-release: usage: package-release TAG BINARY " \
              "OUT_DIR\n", 1, false
          ])
      end
    end
  end

  {
    "prints text that is not JSON" => "echo 'hprb 0.1.0'",
    "prints JSON without a version key" => "echo '{\"name\":\"hprb\"}'",
    "prints JSON that is not an object" => "echo '[]'"
  }.each do |description, body|
    it "rejects a binary that #{description}" do
      Dir.mktmpdir do |dir|
        out, err, status = package(dir, "cli-v0.1.0", binary_body: body)

        expect([out, err, status.exitstatus,
          File.exist?(File.join(dir, "out"))]).to eq([
            "", "package-release: cannot read the version of " \
              "#{File.join(dir, "hprb")}\n", 1, false
          ])
      end
    end
  end

  it "rejects a binary that is not executable" do
    Dir.mktmpdir do |dir|
      binary = File.join(dir, "hprb")
      shim(dir, "hprb", "exit 0")
      File.chmod(0o644, binary)
      shim(dir, "shims/lipo", "echo arm64")
      env = {"PATH" => unbundled_path(File.join(dir, "shims"))}

      out, err, status = capture_unbundled(
        env, script, "cli-v0.1.0", binary, File.join(dir, "out")
      )

      expect([out, err, status.exitstatus,
        File.exist?(File.join(dir, "out"))]).to eq([
          "", "package-release: cannot read the version of #{binary}\n",
          1, false
        ])
    end
  end
end

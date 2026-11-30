require "fileutils"
require "open3"
require "tmpdir"

RSpec.describe "cli/bin/build" do
  def script
    File.expand_path("../../bin/build", __dir__)
  end

  def plan
    [
      "cflag -ffp-contract=off", "define -DSP_INT_OVERFLOW_MODE_RAISE",
      "include /spinel/lib", "link /spinel/sp_json.o",
      "runtime /spinel/libspinel_rt.a", "lib -lm", "lib -L/brew/lib",
      "lib -lssl", "lib -lcrypto"
    ].join("\n")
  end

  def shim(dir, name, body)
    path = File.join(dir, "shims", name)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, "#!/bin/sh\n#{body}\n")
    File.chmod(0o755, path)
  end

  def install_shims(dir)
    shim(dir, "spinel", <<~SH)
      echo "$1" >> "$SPINEL_LOG"
      case "$*" in
        *--print-build*) cat "$PLAN" ;;
        *) while [ $# -gt 0 ]; do
             if [ "$1" = -o ]; then shift; out="$1"; fi
             shift
           done
           echo "c source" > "$out" ;;
      esac
    SH
    shim(dir, "cc", <<~SH)
      echo "$*" > "$CC_LOG"
      while [ $# -gt 0 ]; do
        if [ "$1" = -o ]; then shift; out="$1"; fi
        shift
      done
      echo binary > "$out"
    SH
    shim(dir, "brew", 'echo "/brew"')
    shim(dir, "otool", <<~SH)
      echo "$2:"
      echo "	/usr/lib/libSystem.B.dylib (compatibility version 1.0.0)"
      if [ -n "${OTOOL_EXTRA:-}" ]; then echo "	$OTOOL_EXTRA"; fi
    SH
  end

  def build(dir, *args, extra_library: "", unset_prefix: false)
    root = File.join(dir, "cli")
    FileUtils.mkdir_p(File.join(root, "bin"))
    FileUtils.cp(script, File.join(root, "bin", "build"))
    install_shims(dir)
    File.write(File.join(dir, "plan.txt"), "#{plan}\n")
    env = {
      "PATH" => "#{File.join(dir, "shims")}:#{ENV.fetch("PATH")}",
      "SPINEL_PREFIX" => dir, "PLAN" => File.join(dir, "plan.txt"),
      "CC_LOG" => File.join(dir, "cc.log"),
      "SPINEL_LOG" => File.join(dir, "spinel.log"),
      "OTOOL_EXTRA" => extra_library
    }
    env["SPINEL_PREFIX"] = nil if unset_prefix
    FileUtils.mkdir_p(File.join(dir, "bin"))
    FileUtils.cp(File.join(dir, "shims", "spinel"), File.join(dir, "bin"))
    Open3.capture3(env, File.join(root, "bin", "build"), *args)
  end

  it "names the C file after the output and links the plan statically" do
    Dir.mktmpdir do |dir|
      build(dir, "exe/hprb.rb", "build/one")
      build(dir, "exe/hprb.rb", "build/two")

      files = Dir.children(File.join(dir, "cli", "build")).sort
      command = File.read(File.join(dir, "cc.log"))
      expect([files, command.split]).to eq([
        ["one", "one.c", "one.plan.txt", "two", "two.c", "two.plan.txt"],
        ["-O2", "-ffp-contract=off", "-DSP_INT_OVERFLOW_MODE_RAISE",
          "-I/spinel/lib", "/spinel/sp_json.o", "/spinel/libspinel_rt.a",
          "-lm", "/brew/lib/libssl.a", "/brew/lib/libcrypto.a",
          "build/two.c", "-Wl,-dead_strip", "-o", "build/two"]
      ])
    end
  end

  it "fails when the binary links a library besides libSystem" do
    Dir.mktmpdir do |dir|
      _out, err, status = build(
        dir, extra_library: "/opt/homebrew/lib/libssl.3.dylib"
      )

      expect([status.exitstatus, err]).to eq([
        1, "hprb links more than libSystem:\n" \
          "\t/opt/homebrew/lib/libssl.3.dylib\n"
      ])
    end
  end

  it "passes when the binary links only libSystem" do
    Dir.mktmpdir do |dir|
      _out, err, status = build(dir)

      build_dir = File.join(dir, "cli", "build")
      command = File.read(File.join(dir, "cc.log"))
      entries = File.readlines(File.join(dir, "spinel.log"), chomp: true)
      expect([status.exitstatus, err, Dir.children(build_dir).sort,
        command.split.last(4), entries.uniq]).to eq([
          0, "", ["hprb", "hprb.c", "hprb.plan.txt"],
          ["build/hprb.c", "-Wl,-dead_strip", "-o", "build/hprb"],
          ["exe/hprb.rb"]
        ])
    end
  end

  it "fails when SPINEL_PREFIX is not set" do
    Dir.mktmpdir do |dir|
      _out, err, status = build(dir, unset_prefix: true)

      expect([status.success?, err.include?(
        "SPINEL_PREFIX: set SPINEL_PREFIX to a Spinel install"
      )]).to eq([false, true])
    end
  end
end

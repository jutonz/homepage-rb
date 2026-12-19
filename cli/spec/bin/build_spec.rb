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

  def self.shim(dir, name, body)
    path = File.join(dir, "shims", name)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, "#!/bin/sh\n#{body}\n")
    File.chmod(0o755, path)
  end

  def self.install_shims(dir)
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
      case "$1" in
        -print-file-name=*) echo "/usr/lib/${1#-print-file-name=}"; exit 0 ;;
      esac
      echo "$*" > "$CC_LOG"
      while [ $# -gt 0 ]; do
        if [ "$1" = -o ]; then shift; out="$1"; fi
        shift
      done
      echo binary > "$out"
    SH
    shim(dir, "brew", 'echo "/brew"')
    shim(dir, "uname", 'echo "$UNAME_S"')
    shim(dir, "otool", <<~SH)
      echo "$2:"
      echo "	/usr/lib/libSystem.B.dylib (compatibility version 1.0.0)"
      if [ -n "${OTOOL_EXTRA:-}" ]; then echo "	$OTOOL_EXTRA"; fi
    SH
    shim(dir, "ldd", <<~SH)
      echo "	linux-vdso.so.1 (0x0000ffff8c3e0000)"
      echo "	libm.so.6 => /lib/aarch64-linux-gnu/libm.so.6 (0x0000ffff8c2f0000)"
      echo "	libc.so.6 => /lib/aarch64-linux-gnu/libc.so.6 (0x0000ffff8c140000)"
      echo "	/lib/ld-linux-aarch64.so.1 (0x0000ffff8c3a0000)"
      if [ -n "${LDD_EXTRA:-}" ]; then echo "	$LDD_EXTRA"; fi
    SH
  end

  def self.shim_root
    @shim_root ||= Dir.mktmpdir.tap do |dir|
      install_shims(dir)
      FileUtils.mkdir_p(File.join(dir, "bin"))
      FileUtils.cp(File.join(dir, "shims", "spinel"), File.join(dir, "bin"))
      at_exit { FileUtils.remove_entry(dir) }
    end
  end

  def build(dir, *args, extra_library: "", unset_prefix: false,
    host: "Darwin")
    root = File.join(dir, "cli")
    FileUtils.mkdir_p(File.join(root, "bin"))
    FileUtils.cp(script, File.join(root, "bin", "build"))
    File.write(File.join(dir, "plan.txt"), "#{plan}\n")
    prefix = self.class.shim_root
    env = {
      "PATH" => "#{File.join(prefix, "shims")}:#{ENV.fetch("PATH")}",
      "SPINEL_PREFIX" => prefix, "PLAN" => File.join(dir, "plan.txt"),
      "CC_LOG" => File.join(dir, "cc.log"),
      "SPINEL_LOG" => File.join(dir, "spinel.log"),
      "OTOOL_EXTRA" => extra_library, "LDD_EXTRA" => extra_library,
      "UNAME_S" => host
    }
    env["SPINEL_PREFIX"] = nil if unset_prefix
    Open3.capture3(env, "sh", File.join(root, "bin", "build"), *args)
  end

  it "names the C file after the output and links the plan statically" do
    Dir.mktmpdir do |dir|
      build(dir, "exe/hprb.rb", "build/one")
      build(dir, "exe/hprb.rb", "build/two")

      files = Dir.children(File.join(dir, "cli", "build")).sort
      command = File.read(File.join(dir, "cc.log"))
      expect([files, command.split]).to eq([
        ["one", "one.c", "one.plan.txt", "two", "two.c", "two.plan.txt"],
        ["-O2", "build/two.c", "-ffp-contract=off",
          "-DSP_INT_OVERFLOW_MODE_RAISE", "-I/spinel/lib",
          "/spinel/sp_json.o", "/spinel/libspinel_rt.a", "-lm",
          "/brew/lib/libssl.a", "/brew/lib/libcrypto.a",
          "-Wl,-dead_strip", "-o", "build/two"]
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
        command.split.last(3), entries.uniq]).to eq([
          0, "", ["hprb", "hprb.c", "hprb.plan.txt"],
          ["-Wl,-dead_strip", "-o", "build/hprb"],
          ["exe/hprb.rb"]
        ])
    end
  end

  it "links the plan statically on Linux with the compiler's archives" do
    Dir.mktmpdir do |dir|
      _out, err, status = build(dir, host: "Linux")

      command = File.read(File.join(dir, "cc.log"))
      expect([status.exitstatus, err, command.split]).to eq([
        0, "",
        ["-O2", "build/hprb.c", "-ffp-contract=off",
          "-DSP_INT_OVERFLOW_MODE_RAISE", "-I/spinel/lib",
          "/spinel/sp_json.o", "/spinel/libspinel_rt.a", "-lm",
          "/usr/lib/libssl.a", "/usr/lib/libcrypto.a",
          "-Wl,--gc-sections", "-o", "build/hprb"]
      ])
    end
  end

  it "fails on Linux when the binary links a library besides libc" do
    Dir.mktmpdir do |dir|
      _out, err, status = build(
        dir, host: "Linux",
        extra_library: "libcrypt.so.1 => /lib/libcrypt.so.1 (0x0000ffff)"
      )

      expect([status.exitstatus, err]).to eq([
        1, "hprb links more than the C runtime:\n" \
          "\tlibcrypt.so.1 => /lib/libcrypt.so.1 (0x0000ffff)\n"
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

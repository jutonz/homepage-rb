require_relative "../support/harness"

RSpec.describe Hprb::ConfigFile do
  describe ".default_path" do
    it "is under HOME when XDG_CONFIG_HOME is unset" do
      path = described_class.default_path({"HOME" => "/home/me"})

      expect(path).to eq("/home/me/.config/hprb/config.json")
    end

    it "is under an absolute XDG_CONFIG_HOME when it is set" do
      env = {"HOME" => "/home/me", "XDG_CONFIG_HOME" => "/xdg"}

      path = described_class.default_path(env)

      expect(path).to eq("/xdg/hprb/config.json")
    end

    it "ignores an empty XDG_CONFIG_HOME" do
      env = {"HOME" => "/home/me", "XDG_CONFIG_HOME" => ""}

      path = described_class.default_path(env)

      expect(path).to eq("/home/me/.config/hprb/config.json")
    end

    it "uses an absolute XDG_CONFIG_HOME when HOME is unset" do
      path = described_class.default_path({"XDG_CONFIG_HOME" => "/xdg"})

      expect(path).to eq("/xdg/hprb/config.json")
    end

    it "raises when HOME is unset and XDG_CONFIG_HOME is not usable" do
      envs = [{}, {"HOME" => ""}, {"XDG_CONFIG_HOME" => "rel"},
        {"HOME" => "", "XDG_CONFIG_HOME" => ""}]

      messages = envs.map do |env|
        described_class.default_path(env)
      rescue Hprb::Error => error
        error.message
      end

      expect(messages).to eq(["HOME is not set"] * 4)
    end

    it "ignores a relative XDG_CONFIG_HOME" do
      env = {"HOME" => "/home/me", "XDG_CONFIG_HOME" => "xdg/rel"}

      path = described_class.default_path(env)

      expect(path).to eq("/home/me/.config/hprb/config.json")
    end
  end

  describe "#read" do
    it "returns an empty hash for a missing file" do
      Harness.with_home do |_home, path|
        data = described_class.new(path).read

        expect(data).to eq({})
      end
    end

    it "returns the stored keys" do
      Harness.with_home do |_home, path|
        Harness.seed(path, "{\"url\":\"u\",\"api_token\":\"t\"}\n", 0o600)

        data = described_class.new(path).read

        expect(data).to eq({"url" => "u", "api_token" => "t"})
      end
    end

    it "names the path when the file is not JSON" do
      Harness.with_home do |_home, path|
        Harness.seed(path, "{nope", 0o600)

        action = -> { described_class.new(path).read }

        expect(&action).to raise_error(
          Hprb::Error, "#{path} is not valid JSON"
        )
      end
    end

    it "names the path and the errno class when it cannot read" do
      skip("root reads any file") if Process.euid.zero?
      Harness.with_home do |_home, path|
        Harness.seed(path, "{}", 0o000)

        action = -> { described_class.new(path).read }

        expect(&action).to raise_error(
          Hprb::Error, "cannot read #{path} (Errno::EACCES)"
        )
      end
    end

    it "names the path when the JSON is not an object" do
      Harness.with_home do |_home, path|
        Harness.seed(path, "[1]", 0o600)

        action = -> { described_class.new(path).read }

        expect(&action).to raise_error(
          Hprb::Error, "#{path} is not a JSON object"
        )
      end
    end
  end

  describe "#write" do
    it "writes the keys, a newline, and mode 0600" do
      Harness.with_home do |_home, path|
        described_class.new(path).write("http://x", "tok")

        expect([File.read(path), Harness.mode_of(path)]).to eq(
          ["{\"url\":\"http://x\",\"api_token\":\"tok\"}\n", 0o600]
        )
      end
    end

    it "makes each missing directory with mode 0700" do
      Dir.mktmpdir do |dir|
        path = File.join(dir, "a", "b", "config.json")

        described_class.new(path).write("http://x", "tok")

        modes = ["a", "a/b"].map { |d| Harness.mode_of(File.join(dir, d)) }
        expect(modes).to eq([0o700, 0o700])
      end
    end

    it "replaces an earlier file and sets mode 0600" do
      Harness.with_home do |_home, path|
        Harness.seed(path, "old", 0o644)

        described_class.new(path).write("http://x", "tok")

        expect([File.read(path), Harness.mode_of(path)]).to eq(
          ["{\"url\":\"http://x\",\"api_token\":\"tok\"}\n", 0o600]
        )
      end
    end

    it "names the path and the errno class when it cannot write" do
      Dir.mktmpdir do |dir|
        blocker = File.join(dir, "blocker")
        File.write(blocker, "")
        path = File.join(blocker, "hprb", "config.json")

        action = -> { described_class.new(path).write("http://x", "tok") }

        expect(&action).to raise_error(
          Hprb::Error, "cannot write #{path} (Errno::EEXIST)"
        )
      end
    end
  end
end

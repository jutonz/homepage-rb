require_relative "../support/harness"

RSpec.describe Hprb::CLI, "usage" do
  def help_text
    "usage: hprb [--json] [--version] <command> [options]\n" \
      "commands: login, whoami, gallery list, gallery upload,\n" \
      "  issue comment add, issue comment delete, issue comment edit,\n" \
      "  issue comment list, issue create, issue link add, issue list,\n" \
      "  issue update, issue view, label create, label list, project list\n"
  end

  it "prints the version as JSON with --json" do
    outcome = Harness.run(["--json", "--version"])

    expect(outcome.to_a).to eq([0, "{\"version\":\"0.12.2\"}\n", ""])
  end

  it "lets --version win over a command after it" do
    outcome = Harness.run(["--version", "login"], stdin: "")

    expect(outcome.to_a).to eq([0, "hprb 0.12.2\n", ""])
  end

  it "prints the usage text to stdout for --help and -h" do
    long = Harness.run(["--help"])
    short = Harness.run(["-h"])

    expect([long.status, long.stdout.start_with?("usage: hprb"), long.stderr])
      .to eq([0, true, ""])
    expect(long.stdout).to eq(help_text)
    expect(short.to_a).to eq(long.to_a)
  end

  it "exits 2 with the usage text when there is no command" do
    outcome = Harness.run([])

    expect([outcome.status, outcome.stdout, outcome.stderr]).to eq(
      [2, "", "hprb: #{help_text}"]
    )
  end

  it "exits 2 for an unknown command" do
    outcome = Harness.run(["frob"])

    expect(outcome.to_a).to eq([2, "", "hprb: unknown command: frob\n"])
  end

  it "exits 2 for an unknown global flag" do
    outcome = Harness.run(["--nope", "login"])

    expect(outcome.to_a).to eq([2, "", "hprb: invalid option: --nope\n"])
  end

  it "exits 2 for an unknown command flag" do
    outcome = Harness.run(["login", "--nope"])

    expect(outcome.to_a).to eq([2, "", "hprb: invalid option: --nope\n"])
  end

  it "exits 2 when --url has no value" do
    outcome = Harness.run(["login", "--url"])

    expect(outcome.to_a).to eq([2, "", "hprb: missing argument: --url\n"])
  end

  it "exits 2 for an extra argument to login and to whoami" do
    login = Harness.run(["login", "extra"], stdin: "good-token\n")
    whoami = Harness.run(["whoami", "extra"])

    expect([login.to_a, whoami.to_a]).to eq([
      [2, "", "hprb: unexpected argument: extra\n"],
      [2, "", "hprb: unexpected argument: extra\n"]
    ])
  end

  it "rejects a bad URL before it asks for a token" do
    Harness.with_home do |home, path|
      urls = ["nope", "ftp://example.com", "http://"]

      outcomes = urls.map do |url|
        Harness.run(
          ["login", "--url", url], env: {"HOME" => home}, stdin: ""
        ).to_a
      end

      expect([outcomes, File.exist?(path)]).to eq([
        urls.map { |url| [2, "", "hprb: invalid URL: #{url}\n"] }, false
      ])
    end
  end

  it "rejects a bad URL from the environment" do
    Harness.with_home do |home, _path|
      env = {"HOME" => home, "HPRB_URL" => "nope"}

      outcome = Harness.run(["login"], env:, stdin: "")

      expect(outcome.to_a).to eq([2, "", "hprb: invalid URL: nope\n"])
    end
  end

  it "names the first of two extra arguments" do
    outcome = Harness.run(["login", "one", "two"], stdin: "good-token\n")

    expect(outcome.to_a).to eq([2, "", "hprb: unexpected argument: one\n"])
  end

  it "keeps errors as one stderr line and no stdout under --json" do
    outcome = Harness.run(["--json", "frob"])

    expect(outcome.to_a).to eq([2, "", "hprb: unknown command: frob\n"])
  end

  it "prepares the trust store in the env it was given" do
    Harness.with_home do |home, _path|
      bundle = File.join(home, "bundle.pem")
      File.write(bundle, "pem")
      stub_const("Hprb::TrustStore::SYSTEM_BUNDLE", bundle)
      env = {"HOME" => home}
      before = ENV["SSL_CERT_FILE"]

      Harness.run(["whoami"], env:)

      expect([env["SSL_CERT_FILE"], ENV["SSL_CERT_FILE"]]).to eq(
        [bundle, before]
      )
    end
  end

  it "exits 1 with HOME is not set when login has no HOME" do
    outcome = Harness.run(["login"], env: {}, stdin: "good-token\n")

    expect(outcome.to_a).to eq([1, "", "hprb: HOME is not set\n"])
  end

  it "reports an invalid --url before HOME is not set" do
    outcome = Harness.run(
      ["login", "--url", "nope"], env: {}, stdin: "good-token\n"
    )

    expect(outcome.to_a).to eq([2, "", "hprb: invalid URL: nope\n"])
  end
end

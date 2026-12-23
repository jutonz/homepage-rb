require_relative "../support/harness"

RSpec.describe Hprb::CLI, "help" do
  top = "usage: hprb [--json] [--version] <command> [options]"
  groups = [
    "gallery", "issue", "issue comment", "issue link", "label", "project"
  ]
  commands = [
    "login", "whoami", "gallery list", "gallery upload", "issue list",
    "issue view", "issue create", "issue update", "issue delete",
    "issue comment list", "issue comment add", "issue comment edit",
    "issue comment delete",
    "issue link add", "label list", "label create", "project list"
  ]
  accepted_flags = [
    "--url", "--gallery", "--project", "--status", "--all", "--search",
    "--label", "--title", "--description", "--description-file", "--parent",
    "--pr-url", "--add-label", "--remove-label", "--body-file", "--json"
  ]
  usage_errors = {
    "gallery upload" => [["gallery", "upload", "--gallery", "7"]],
    "gallery upload again" => [["gallery", "upload", "a.jpg"]],
    "issue create" => [["issue", "create", "--title", "T"]],
    "issue update" => [["issue", "update"]],
    "issue delete" => [["issue", "delete"]],
    "issue comment delete" => [["issue", "comment", "delete", "INFRA-1"]],
    "issue comment edit" => [["issue", "comment", "edit", "INFRA-1", "1"]],
    "issue comment list" => [["issue", "comment", "list"]],
    "issue link add" => [["issue", "link", "add", "INFRA-1", "frob", "I-2"]],
    "label create" => [["label", "create"]],
    "issue view" => [["issue", "view"]]
  }

  def expected_help(path)
    "#{Hprb::Help.text(path)}\n"
  end

  def help_outcome(argv)
    Harness.run(argv, env: {"HOME" => "/nonexistent"}).to_a
  end

  it "prints the top-level text for --help, -h, --json --help and --he" do
    argvs = [["--help"], ["-h"], ["--json", "--help"], ["--he"]]

    outcomes = argvs.map { |argv| Harness.run(argv).to_a }

    expect(outcomes).to eq([[0, expected_help(""), ""]] * 4)
    expect(expected_help("")).to start_with("#{top}\n\ncommands:\n  login\n")
  end

  it "prints the top-level text as a usage error when there is no command" do
    plain = Harness.run([])
    json = Harness.run(["--json"])

    expect(plain.to_a).to eq([2, "", "hprb: #{expected_help("")}"])
    expect(json.to_a).to eq(plain.to_a)
  end

  groups.each do |group|
    it "prints the help of #{group} for --help and -h with exit 0" do
      words = group.split

      long = help_outcome(words + ["--help"])
      short = help_outcome(words + ["-h"])

      expect(long).to eq([0, expected_help(group), ""])
      expect(short).to eq(long)
    end

    it "prints the help of #{group} as a usage error with no subcommand" do
      outcome = Harness.run(group.split)

      expect(outcome.to_a).to eq([2, "", "hprb: #{expected_help(group)}"])
    end
  end

  it "prints the issue help for the help flag before an extra word" do
    outcome = help_outcome(["issue", "--help", "comment"])

    expect(outcome).to eq([0, expected_help("issue"), ""])
  end

  it "prints the group help when --json comes before the group" do
    bare = Harness.run(["--json", "issue"])
    help = help_outcome(["--json", "issue", "--help"])

    expect(bare.to_a).to eq([2, "", "hprb: #{expected_help("issue")}"])
    expect(help).to eq([0, expected_help("issue"), ""])
  end

  it "prints the unknown command line and the group help for a group" do
    cases = {
      ["issue", "frob"] => ["issue", "issue"],
      ["issue", "comment", "frob"] => ["issue comment", "issue comment"],
      ["issue", "link", "frob"] => ["issue link", "issue link"],
      ["label", "frob"] => ["label", "label"]
    }

    outcomes = cases.keys.map { |argv| Harness.run(argv).to_a }

    expected = cases.map do |argv, (group, _)|
      [2, "", "hprb: unknown #{group} command: #{argv.last}\n" \
        "#{expected_help(group)}"]
    end
    expect(outcomes).to eq(expected)
  end

  it "prints only the error line for an unknown gallery or project command" do
    gallery = Harness.run(["gallery", "frob"])
    project = Harness.run(["project", "frob"])

    expect(gallery.to_a)
      .to eq([2, "", "hprb: unknown gallery command: frob\n"])
    expect(project.to_a)
      .to eq([2, "", "hprb: unknown project command: frob\n"])
  end

  commands.each do |path|
    it "prints the help of #{path} for every spelling of the help flag" do
      words = path.split
      flags = ["--help", "-h", "--hel", "--he", "--h", "-hx"]

      outcomes = flags.map { |flag| help_outcome(words + [flag]) }

      expect(outcomes).to eq([[0, expected_help(path), ""]] * 6)
      expect(expected_help(path)).to start_with("usage: hprb #{path}")
    end

    it "lists in the help of #{path} each flag that its parser accepts" do
      env = {"HOME" => "/nonexistent"}
      options = Hprb::Help.text(path).split("\n\n")[2].lines.drop(1)
      listed = options.map do |line|
        line[2..].split(/ {2,}/).first.split.first
      end

      accepted = accepted_flags.select do |flag|
        outcome = Harness.run(path.split + [flag, "x", "--nope"], env:)
        outcome.stderr == "hprb: invalid option: --nope\n"
      end

      expect(accepted).to include("--json")
      expect(listed).to include(*accepted)
    end

    it "accepts each flag that the help of #{path} lists" do
      lines = Hprb::Help.text(path).split("\n\n")[2].lines.drop(1)
      flags = lines.map { |line| line[2..].split(/ {2,}/).first }
      flags = flags.select { |flag| flag.start_with?("--") }
      argvs = flags.map do |flag|
        name, value = flag.split
        path.split + [name] + (value ? ["x"] : [])
      end

      outcomes = argvs.map { |argv| help_outcome(argv + ["--nope"]) }
      valid = argvs.map { |argv| help_outcome(argv) }

      expect(flags).to include("--json")
      expect(outcomes.map { |outcome| outcome[2] }).to all(
        eq("hprb: invalid option: --nope\n")
      )
      expect(valid.map { |outcome| outcome[2] }).to all(
        satisfy { |text| !text.include?("invalid option") }
      )
    end
  end

  it "sends no request for help after a positional argument" do
    Harness.with_server do |server|
      env = Harness.env_for(server)

      long = Harness.run(
        ["issue", "comment", "add", "HPRB-1", "--help"], env:
      )
      short = Harness.run(["issue", "comment", "add", "HPRB-1", "-h"], env:)

      expect(long.to_a)
        .to eq([0, expected_help("issue comment add"), ""])
      expect(short.to_a).to eq(long.to_a)
      expect(server.requests).to eq([])
    end
  end

  it "sends the request when the same command has no help flag" do
    Harness.with_server do |server|
      argv = ["issue", "comment", "add", "INFRA-1", "--body-file", "-"]

      outcome = Harness.run(
        argv, env: Harness.env_for(server), stdin: "note"
      )

      expect(outcome.status).to eq(0)
      expect(server.requests.size).to eq(1)
    end
  end

  it "prints help, not a usage error, when an argument is missing or bad" do
    cases = {
      ["issue", "comment", "add", "--help"] => "issue comment add",
      ["issue", "create", "--help"] => "issue create",
      ["issue", "link", "add", "HPRB-1", "frob", "--help"] =>
        "issue link add",
      ["issue", "list", "--all", "--status", "ready", "--help"] =>
        "issue list",
      ["issue", "create", "--title", "--help"] => "issue create"
    }

    outcomes = cases.keys.map { |argv| help_outcome(argv) }

    expect(outcomes).to eq(cases.values.map { |p| [0, expected_help(p), ""] })
  end

  it "reads no stdin and writes no config for login --help" do
    Harness.with_home do |home, path|
      stdin = StringIO.new("token\n")
      out = StringIO.new
      cli = described_class.new({"HOME" => home}, stdin, out, StringIO.new)

      status = Harness.call(cli, ["login", "--help"])

      expect([status, out.string]).to eq([0, expected_help("login")])
      expect([stdin.pos, File.exist?(path)]).to eq([0, false])
    end
  end

  it "reads the token when login has no help flag" do
    Harness.with_home do |home, _path|
      stdin = StringIO.new("token\n")
      cli = described_class.new(
        {"HOME" => home, "HPRB_URL" => "http://127.0.0.1:1"},
        stdin, StringIO.new, StringIO.new
      )

      Harness.call(cli, ["login"])

      expect(stdin.pos).to eq(6)
    end
  end

  it "prints no token prompt for login --help on a terminal" do
    terminal = Class.new(StringIO) do
      def tty?
        true
      end
    end
    out = StringIO.new
    err = StringIO.new
    cli = described_class.new({}, terminal.new("token\n"), out, err)

    status = Harness.call(cli, ["login", "--help"])

    expect([status, out.string, err.string])
      .to eq([0, expected_help("login"), ""])
  end

  it "prints help for login with a bad URL and with no HOME" do
    bad_url = Harness.run(["login", "--url", "nope", "--help"], stdin: "")
    no_home = Harness.run(["login", "--help"], env: {}, stdin: "")
    without_help = Harness.run(["login"], env: {}, stdin: "token\n")

    expect(bad_url.to_a).to eq([0, expected_help("login"), ""])
    expect(no_home.to_a).to eq([0, expected_help("login"), ""])
    expect(without_help.to_a).to eq([1, "", "hprb: HOME is not set\n"])
  end

  it "prints help with an empty HOME and no config file" do
    Harness.with_home do |home, path|
      env = {"HOME" => home}

      whoami = Harness.run(["whoami", "--help"], env:)
      list = Harness.run(["issue", "list", "--help"], env:)

      expect(whoami.to_a).to eq([0, expected_help("whoami"), ""])
      expect(list.to_a).to eq([0, expected_help("issue list"), ""])
      expect(File.exist?(path)).to eq(false)
    end
  end

  it "prints help even when the config file cannot be read" do
    Harness.with_home do |home, path|
      Harness.seed(path, "{}", 0o000)
      env = {"HOME" => home}

      help = Harness.run(["whoami", "--help"], env:)
      plain = Harness.run(["whoami"], env:)

      expect(help.to_a).to eq([0, expected_help("whoami"), ""])
      expect(plain.status).not_to eq(0)
    end
  end

  it "prints text help, not JSON, when --json is given" do
    after = help_outcome(["issue", "view", "HPRB-1", "--json", "--help"])
    before = help_outcome(["--json", "issue", "view", "--help"])
    group = help_outcome(["--json", "issue", "--help"])

    expect(after).to eq([0, expected_help("issue view"), ""])
    expect(before).to eq(after)
    expect(group).to eq([0, expected_help("issue"), ""])
  end

  it "prints the top-level help for --help before a command" do
    plain = help_outcome(["--help", "issue"])
    deep = help_outcome(["-h", "issue", "comment", "add"])

    expect(plain).to eq([0, expected_help(""), ""])
    expect(deep).to eq(plain)
  end

  usage_errors.each do |name, (argv)|
    it "ends the usage error of #{name} with the hint" do
      path = name.sub(" again", "")

      outcome = Harness.run(argv, env: {"HOME" => "/nonexistent"})

      expect(outcome.to_a).to eq(
        [2, "", "hprb: #{Hprb::Help.usage(path)}\n"]
      )
      expect(outcome.stderr.lines.last)
        .to eq("run 'hprb #{path} --help' for details\n")
    end
  end

  it "prints the usage line and the hint for a missing --body-file" do
    outcome = Harness.run(["issue", "comment", "add", "HPRB-1"])

    expect(outcome.to_a).to eq([
      2, "",
      "hprb: usage: hprb issue comment add IDENTIFIER --body-file PATH\n" \
      "run 'hprb issue comment add --help' for details\n"
    ])
  end

  it "keeps the first line of nothing to update before the usage" do
    outcome = Harness.run(["issue", "update", "INFRA-1"])

    expect(outcome.to_a).to eq(
      [2, "", "hprb: nothing to update\n#{Hprb::Help.usage("issue update")}\n"]
    )
  end

  it "keeps the output of an error that prints no usage line" do
    cases = {
      ["login", "--nope"] => "hprb: invalid option: --nope\n",
      ["login", "extra"] => "hprb: unexpected argument: extra\n",
      ["frob"] => "hprb: unknown command: frob\n",
      ["issue", "list", "--all", "--status", "ready"] =>
        "hprb: --all and --status cannot be used together\n",
      ["issue", "create", "--project", "P", "--title", "T", "--description",
        "a", "--description-file", "b"] =>
        "hprb: --description and --description-file cannot be used " \
        "together\n",
      ["issue", "update", "INFRA-1", "--add-label", "A", "--remove-label",
        "A"] => "hprb: --add-label and --remove-label both name A\n"
    }

    outcomes = cases.keys.map { |argv| Harness.run(argv, stdin: "t\n").to_a }

    expect(outcomes).to eq(cases.values.map { |text| [2, "", text] })
  end

  it "keeps needless argument and invalid option for odd help words" do
    needless = Harness.run(["login", "--help=x"])
    invalid = Harness.run(["login", "--helpx"])

    expect(needless.to_a).to eq([2, "", "hprb: needless argument: --help=x\n"])
    expect(invalid.to_a).to eq(
      [2, "", "hprb: invalid option: --helpx\nDid you mean?  help\n"]
    )
  end

  it "prints the help for an abbreviated flag after an argument or a group" do
    view = help_outcome(["issue", "view", "INFRA-1", "--he"])
    group = help_outcome(["issue", "--h"])

    expect(view).to eq([0, expected_help("issue view"), ""])
    expect(group).to eq([0, expected_help("issue"), ""])
  end

  it "reads no stdin for comment add --body-file - with --help" do
    Harness.with_server do |server|
      stdin = StringIO.new("note")
      out = StringIO.new
      cli = described_class.new(
        Harness.env_for(server), stdin, out, StringIO.new
      )

      argv = ["issue", "comment", "add", "HPRB-1", "--body-file", "-", "-h"]

      status = Harness.call(cli, argv)

      expect([status, out.string])
        .to eq([0, expected_help("issue comment add")])
      expect([stdin.pos, server.requests]).to eq([0, []])
    end
  end

  it "prints the help of the deepest known path" do
    cases = {
      ["issue", "frob", "--help"] => "issue",
      ["issue", "comment", "frob", "--help"] => "issue comment",
      ["issue", "view", "INFRA-1", "extra", "--help"] => "issue view",
      ["issue", "--json", "view", "--help"] => "issue"
    }

    outcomes = cases.keys.map { |argv| help_outcome(argv) }

    expect(outcomes).to eq(cases.values.map { |p| [0, expected_help(p), ""] })
  end

  it "keeps the unknown command error for a help word after it" do
    long = Harness.run(["frob", "--help"])
    short = Harness.run(["frob", "-h"])

    expect(long.to_a).to eq([2, "", "hprb: unknown command: frob\n"])
    expect(short.to_a).to eq(long.to_a)
  end
end

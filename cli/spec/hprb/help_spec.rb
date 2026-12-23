require "json"
require_relative "../support/harness"
require_relative "../support/help_entries"

RSpec.describe "Hprb::Help" do
  command_usage = {
    "login" => ["usage: hprb login [--url URL]"],
    "whoami" => ["usage: hprb whoami"],
    "gallery list" => ["usage: hprb gallery list"],
    "gallery upload" => ["usage: hprb gallery upload --gallery ID FILE..."],
    "issue list" => [
      "usage: hprb issue list [--project KEY] [--status LIST | --all]",
      "  [--search TEXT] [--label NAME]..."
    ],
    "issue view" => ["usage: hprb issue view IDENTIFIER"],
    "issue create" => [
      "usage: hprb issue create --project KEY --title TITLE [--status KEY]",
      "  [--description TEXT | --description-file PATH]",
      "  [--label NAME]... [--parent IDENTIFIER]"
    ],
    "issue update" => [
      "usage: hprb issue update IDENTIFIER [--title TITLE] [--status KEY]",
      "  [--pr-url URL] [--description TEXT | --description-file PATH]",
      "  [--add-label NAME]... [--remove-label NAME]... [--parent IDENTIFIER]"
    ],
    "issue delete" => ["usage: hprb issue delete IDENTIFIER"],
    "issue comment list" => ["usage: hprb issue comment list IDENTIFIER"],
    "issue comment add" => [
      "usage: hprb issue comment add IDENTIFIER --body-file PATH"
    ],
    "issue comment edit" => [
      "usage: hprb issue comment edit IDENTIFIER COMMENT_ID --body-file PATH"
    ],
    "issue comment delete" => [
      "usage: hprb issue comment delete IDENTIFIER COMMENT_ID"
    ],
    "issue link add" => [
      "usage: hprb issue link add IDENTIFIER",
      "  blocks|blocked_by|related|duplicate_of|duplicated_by OTHER"
    ],
    "label list" => ["usage: hprb label list"],
    "label create" => ["usage: hprb label create NAME"],
    "project list" => ["usage: hprb project list"]
  }
  group_lines = {
    "gallery" => ["gallery {list | upload}"],
    "issue comment" => ["issue comment {list | add | edit | delete}"],
    "issue link" => ["issue link add"],
    "label" => ["label {list | create}"],
    "project" => ["project list"]
  }
  example_counts = Hash.new(1).merge(
    "login" => 2, "issue list" => 3, "issue create" => 2,
    "issue update" => 2, "issue comment add" => 2, "issue comment edit" => 2,
    "issue link add" => 2
  )

  def section_of(text, name)
    text.split("\n\n").find { |part| part.start_with?(name) }
  end

  def command_help(path)
    Hprb::Help.text(path)
  end

  it "prints the top-level text, one line per command group" do
    text = Hprb::Help.text("")

    expect(text).to eq(<<~TEXT.chomp)
      usage: hprb [--json] [--version] <command> [options]

      commands:
        login
        whoami
        gallery {list | upload}
        issue {list | view | create | update | delete}
        issue comment {list | add | edit | delete}
        issue link add
        label {list | create}
        project list

      run 'hprb <command> --help' for details
    TEXT
  end

  it "prints the text of a group that holds nested groups" do
    text = Hprb::Help.text("issue")

    expect(text).to eq(<<~TEXT.chomp)
      usage: hprb issue <command> [options]

      commands:
        issue {list | view | create | update | delete}
        issue comment {list | add | edit | delete}
        issue link add

      run 'hprb <command> --help' for details
    TEXT
  end

  group_lines.each do |group, lines|
    it "lists only the lines of #{group} in its group text" do
      text = Hprb::Help.text(group)

      expect(text).to eq(
        "usage: hprb #{group} <command> [options]\n\ncommands:\n" \
        "#{lines.map { |line| "  #{line}" }.join("\n")}\n\n" \
        "run 'hprb <command> --help' for details"
      )
    end
  end

  it "prints the text of a command in five sections" do
    text = Hprb::Help.text("issue comment add")

    expect(text).to eq(<<~TEXT.chomp)
      usage: hprb issue comment add IDENTIFIER --body-file PATH

      Add a comment to an issue.

      options:
        --body-file PATH  Read the body from PATH, or from stdin when
                          PATH is -. Required.
        --json            Print the new comment as JSON.
        -h, --help        Print this help.

      examples:
        hprb issue comment add INFRA-12 --body-file note.md
        hprb issue comment add INFRA-12 --body-file - < note.md

      json:
        {
          "comment": {
            "id": 3,
            "body": "Fixed in the next deploy.",
            "created_at": "2026-12-02T10:00:00.000Z",
            "updated_at": "2026-12-02T10:00:00.000Z",
            "via": "agent"
          }
        }
    TEXT
  end

  it "returns nil for a path that is no group and no command" do
    unknown = ["frob", "issue frob", "issue comment add extra"]

    results = unknown.map { |path| Hprb::Help.text(path) }

    expect(results).to eq([nil, nil, nil])
  end

  command_usage.each do |path, usage|
    it "prints #{path} with every section and no line over 80 columns" do
      text = command_help(path)

      parts = text.split("\n\n")
      expect(parts.size).to eq(5)
      expect(parts[0]).to eq(usage.join("\n"))
      expect(parts[1]).to match(/\A[A-Z][^\n]*\.\z/)
      expect(parts[2]).to start_with("options:\n")
      heading = (example_counts[path] == 1) ? "example:" : "examples:"
      expect(parts[3].lines.map(&:chomp)[0]).to eq(heading)
      expect(parts[3].lines.size - 1).to eq(example_counts[path])
      expect(parts[4]).to start_with("json:\n")
      expect(text.lines.map { |line| line.chomp.size }.max).to be <= 80
      expect(text).not_to include("hprb.rb")
      expect(text).not_to include("Usage:")
    end

    it "starts each example of #{path} with hprb and the path" do
      examples = section_of(command_help(path), "example").lines.drop(1)

      expect(examples.map { |line| line.chomp.sub(/\A  /, "") })
        .to all(start_with("hprb #{path} ").or(eq("hprb #{path}")))
    end

    it "lists --json and -h, --help in the options of #{path}" do
      options = section_of(command_help(path), "options:").lines.drop(1)

      flags = options.map { |line| line[2..].split(/ {2,}/).first }
      expect(flags).to include("--json", "-h, --help")
    end

    it "lines up the descriptions of the options of #{path}" do
      options = section_of(command_help(path), "options:").lines.drop(1)

      json_row = options.find { |line| line.include?("--json") }
      column = json_row.index(/ {2}\S/, 2) + 2
      cells = options.map { |line| line[0...column].strip }
      expect(column).to eq(cells.map(&:size).max + 4)
      expect(options.map { |line| line[column - 2, 2] }).to all(eq("  "))
      expect(options.map { |line| line[column] }).to all(match(/\S/))
    end

    it "ends each option description of #{path} with a full stop" do
      rows = section_of(command_help(path), "options:").lines.drop(1)

      starts = rows.each_index.reject { |i| rows[i].start_with?("   ") }
      ends = (starts.drop(1) + [rows.size]).map { |i| i - 1 }

      expect(ends.map { |i| rows[i].chomp }).to all(end_with("."))
    end

    it "prints the JSON sample of #{path} as JSON" do
      json = section_of(command_help(path), "json:").lines.drop(1)

      sample = JSON.parse(json.map { |line| line.sub(/\A  /, "") }.join)

      expect(sample).to be_a(Hash)
      expect(json.map { |line| line.chomp.size }.max).to be <= 80
    end

    it "ends the usage error of #{path} with its hint" do
      text = Hprb::Help.usage(path)

      expect(text).to eq(
        "#{usage.join("\n")}\nrun 'hprb #{path} --help' for details"
      )
      expect(text.lines.map { |line| line.chomp.size }.max).to be <= 80
    end
  end

  it "prints the longest example in full" do
    example = "  hprb issue create --project INFRA --title Plan " \
      "--description-file - < plan.md"

    text = Hprb::Help.text("issue create")

    expect(text).to include(example)
    expect(example.size).to be <= 80
  end

  it "wraps a description onto a second line under the first" do
    text = Hprb::Help.text("issue list")

    expect(text).to include(
      "  --label NAME   Show only the issues with this label. Repeat\n" \
      "                 it to require every label.\n"
    )
  end

  it "describes the flags that take a value and the flags that do not" do
    text = Hprb::Help.text("issue list")

    expect(text).to include("  --project KEY  Show only the issues of")
    expect(text).to include("  --all          Show the issues in every status.")
  end

  describe ".requested" do
    it "returns nil when no word asks for help" do
      words = [
        ["issue", "view", "INFRA-1"], ["login"], ["issue", "--json"],
        ["login", "--help"]
      ]

      results = words.map { |list| Hprb::Help.requested(list) }

      expect(results).to eq([nil, nil, nil, "login"])
    end

    it "returns the longest leading path that is known" do
      cases = {
        ["issue", "comment", "add", "HPRB-1", "--help"] =>
          "issue comment add",
        ["issue", "--help"] => "issue",
        ["issue", "--help", "comment"] => "issue",
        ["issue", "frob", "--help"] => "issue",
        ["issue", "comment", "frob", "--help"] => "issue comment",
        ["issue", "view", "INFRA-1", "extra", "--help"] => "issue view",
        ["issue", "--json", "view", "--help"] => "issue",
        ["issue", "create", "--title", "--help"] => "issue create"
      }

      results = cases.keys.map { |words| Hprb::Help.requested(words) }

      expect(results).to eq(cases.values)
    end

    it "returns nil when the first word is no group and no command" do
      words = [["frob", "--help"], ["frob", "-h"], ["login", "-h"]]

      results = words.map { |list| Hprb::Help.requested(list) }

      expect(results).to eq([nil, nil, "login"])
    end

    it "reads --h, --he, --hel and any word that starts with -h as help" do
      words = ["--h", "--he", "--hel", "-h", "-hx", "--help"]

      results = words.map { |word| Hprb::Help.requested(["login", word]) }

      expect(results).to eq(["login"] * 6)
    end

    it "does not read a longer or a similar word as help" do
      words = ["--helpx", "--help=x", "--hello", "-x", "help", "--json"]

      results = words.map { |word| Hprb::Help.requested(["login", word]) }

      expect(results).to eq([nil] * 6)
    end
  end

  describe "a table with a new entry" do
    include HelpEntries

    it "lists a new verb of an existing group in table order" do
      table = Hprb::Help::COMMANDS + [entry("label delete")]
      stub_const("Hprb::Help::COMMANDS", table)

      top = Hprb::Help.text("")
      group = Hprb::Help.text("label")
      own = Hprb::Help.text("label delete")

      expect(top).to include("  label {list | create | delete}\n")
      expect(group).to include("  label {list | create | delete}\n")
      expect(own).to start_with("usage: hprb label delete\n\nDo it.")
    end

    it "lists a new group with its own group help" do
      table = Hprb::Help::COMMANDS + [entry("user list")]
      stub_const("Hprb::Help::COMMANDS", table)

      top = Hprb::Help.text("")
      group = Hprb::Help.text("user")

      expect(top).to include("  project list\n  user list\n")
      expect(group).to eq(
        "usage: hprb user <command> [options]\n\ncommands:\n  user list\n\n" \
        "run 'hprb <command> --help' for details"
      )
    end

    it "prints the command help when a command shares its name with a group" do
      table = Hprb::Help::COMMANDS + [entry("user"), entry("user list")]
      stub_const("Hprb::Help::COMMANDS", table)

      own = Hprb::Help.text("user")
      top = Hprb::Help.text("")

      expect(own).to start_with("usage: hprb user\n\nDo it.")
      expect(top).to include("  user\n  user list\n")
    end

    it "leaves out a group whose name starts with the letters of another" do
      table = Hprb::Help::COMMANDS + [entry("labelx list")]
      stub_const("Hprb::Help::COMMANDS", table)

      text = Hprb::Help.text("label")

      expect(text).to include("  label {list | create}\n")
      expect(text).not_to include("labelx")
    end

    it "prints the help of a new group and a new command through the CLI" do
      table = Hprb::Help::COMMANDS + [entry("user list")]
      stub_const("Hprb::Help::COMMANDS", table)
      env = {"HOME" => "/nonexistent"}

      group = Harness.run(["user", "--help"], env:)
      own = Harness.run(["user", "list", "--help"], env:)

      expect(group.to_a).to eq([0, "#{Hprb::Help.text("user")}\n", ""])
      expect(own.to_a).to eq([0, "#{Hprb::Help.text("user list")}\n", ""])
    end

    it "lists a new command with no group as a line of its own" do
      table = Hprb::Help::COMMANDS + [entry("logout")]
      stub_const("Hprb::Help::COMMANDS", table)

      top = Hprb::Help.text("")
      own = Hprb::Help.text("logout")
      words = Hprb::Help.requested(["logout", "--help"])

      expect(top).to include("  project list\n  logout\n")
      expect(own).to start_with("usage: hprb logout\n")
      expect(words).to eq("logout")
    end
  end
end

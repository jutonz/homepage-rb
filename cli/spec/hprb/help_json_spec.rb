require "json"
require_relative "../support/harness"

RSpec.describe "Hprb::Help JSON samples" do
  runs = {
    "login" => [["login"], "good-token\n"],
    "whoami" => [["whoami"], ""],
    "gallery list" => [["gallery", "list"], ""],
    "gallery upload" => [["gallery", "upload", "--gallery", "7", "FILE"], ""],
    "issue list" => [["issue", "list"], ""],
    "issue view" => [["issue", "view", "INFRA-1"], ""],
    "issue create" => [
      ["issue", "create", "--project", "INFRA", "--title", "T"], ""
    ],
    "issue update" => [
      ["issue", "update", "INFRA-1", "--status", "done"], ""
    ],
    "issue delete" => [["issue", "delete", "INFRA-1"], ""],
    "issue comment list" => [["issue", "comment", "list", "INFRA-1"], ""],
    "issue comment add" => [
      ["issue", "comment", "add", "INFRA-1", "--body-file", "-"], "x"
    ],
    "issue comment edit" => [
      ["issue", "comment", "edit", "INFRA-1", "1", "--body-file", "-"], "x"
    ],
    "issue comment delete" => [
      ["issue", "comment", "delete", "INFRA-1", "1"], ""
    ],
    "issue link add" => [
      ["issue", "link", "add", "INFRA-1", "blocks", "INFRA-2"], ""
    ],
    "label list" => [["label", "list"], ""],
    "label create" => [["label", "create", "New"], ""],
    "project list" => [["project", "list"], ""]
  }

  def shape(value)
    case value
    when Hash then value.to_h { |key, item| [key, shape(item)] }
    when Array
      value.map { |item| shape(item) }.select { |item| item.is_a?(Hash) }
        .reduce({}) { |merged, item| merged.merge(item) }
    else :leaf
    end
  end

  def sample_shape(path)
    command = Hprb::Help::COMMANDS.find { |entry| entry.path == path }
    shape(JSON.parse(command.json))
  end

  def real_shape(args, stdin)
    Harness.with_home do |home, _path|
      Harness.with_files("a.jpg" => "abc") do |dir|
        Harness.with_server do |server|
          argv = args.map { |arg| (arg == "FILE") ? "#{dir}/a.jpg" : arg }
          env = Harness.env_for(server).merge("HOME" => home)

          outcome = Harness.run(["--json"] + argv, env:, stdin:)

          expect(outcome.status).to eq(0)
          return shape(JSON.parse(outcome.stdout.lines.last))
        end
      end
    end
  end

  runs.each do |path, (args, stdin)|
    it "gives the sample of #{path} the keys of its real JSON output" do
      real = real_shape(args, stdin)

      sample = sample_shape(path)

      expect(sample).to eq(real)
    end
  end

  it "ends the url of each sample Issue in its own identifier" do
    walk = lambda do |value|
      case value
      when Hash
        own = []
        own << value if value.key?("url") && value.key?("identifier")
        own + value.values.flat_map { walk.call(it) }
      when Array then value.flat_map { walk.call(it) }
      else []
      end
    end

    issues = Hprb::Help::COMMANDS.flat_map do |command|
      command.json ? walk.call(JSON.parse(command.json)) : []
    end

    expect(issues.size).to be > 0
    expect(issues.map { it["url"].end_with?("/#{it["identifier"]}") })
      .to all(be(true))
  end

  it "gives each list sample two entries" do
    lists = {
      "gallery list" => "galleries", "gallery upload" => "images",
      "label list" => "labels", "project list" => "projects"
    }

    sizes = lists.map do |path, key|
      command = Hprb::Help::COMMANDS.find { |entry| entry.path == path }
      JSON.parse(command.json)[key].size
    end

    expect(sizes).to eq([2, 2, 2, 2])
  end

  it "compares the objects inside an array and ignores arrays of strings" do
    real = shape({"issue" => {"labels" => [], "links" => [{"type" => "a"}]}})
    sample = shape(
      {"issue" => {"labels" => ["Backup"], "links" => [{"type" => "b"}]}}
    )

    expect(sample).to eq(real)
  end

  it "fails when the real output has a key that the sample lacks" do
    real = shape({"issue" => {"title" => "T", "extra" => 1}})
    sample = shape({"issue" => {"title" => "T"}})

    expect(sample).not_to eq(real)
  end

  it "fails when the sample has a key that the real output lacks" do
    real = shape({"issue" => {"title" => "T"}})
    sample = shape({"issue" => {"title" => "T", "extra" => 1}})

    expect(sample).not_to eq(real)
  end
end

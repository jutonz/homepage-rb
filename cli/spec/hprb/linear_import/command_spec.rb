require "stringio"
require_relative "../../support/fake_import_clis"

RSpec.describe Hprb::LinearImport::Command do
  def pull
    ["https://github.com/o/r/pull/8", "2026-01-01T00:00:00Z"]
  end

  def linear(number, **)
    FakeImportClis.linear_issue(number, **)
  end

  def fake(issues = [], team: "HPRB", project: "HPRB", labels: [], **)
    FakeImportClis::Fake.new(
      teams: {team => issues}, projects: {project => nil}, labels:, **
    )
  end

  def run(runner, *argv)
    out = StringIO.new
    err = StringIO.new
    status = described_class.new(out, err, runner:).run(argv)
    [status, out.string, err.string]
  rescue SystemExit => error
    ["exit #{error.status}", out.string, err.string]
  end

  def import(runner, *extra)
    run(runner, "--team", "HPRB", "--project", "HPRB", *extra)
  end

  def body(number)
    "Body #{number}\n\n#{FakeImportClis.backlink("HPRB-#{number}")}"
  end

  def create_next(runner)
    runner.json(
      "hprb", "--json", "issue", "create", "--project", "HPRB",
      "--title", "next"
    ).dig("issue", "identifier")
  end

  def summary(**counts)
    {created: 0, updated: 0, placeholders: 0, labels: 0, comments: 0,
     links: 0, warnings: 0}.merge(counts).then do |all|
      ["Issues created: #{all[:created]}",
        "Issues updated: #{all[:updated]}",
        "Placeholders created: #{all[:placeholders]}",
        "Labels created: #{all[:labels]}",
        "Comments added: #{all[:comments]}",
        "Issue links added: #{all[:links]}",
        "Warnings: #{all[:warnings]}"].join("\n") + "\n"
    end
  end

  it "imports each issue in every state, archived and trashed too" do
    states = [
      ["Triage", "triage"], ["Backlog", "backlog"], ["Todo", "unstarted"],
      ["In Progress", "started"], ["Done", "completed"],
      ["Canceled", "canceled"], ["Duplicate", "duplicate"]
    ]
    issues = states.each_with_index.map do |state, index|
      linear(index + 1, state:, archived: index.odd?, trashed: index == 6)
    end
    runner = fake(issues)

    status, out, err = import(runner)

    expect([status, err]).to eq([0, ""])
    expect(runner.issues("HPRB").map { it["status"] }).to eq(
      %w[backlog backlog ready in_progress done cancelled cancelled]
    )
    expect(out).to eq(summary(created: 7))
  end

  it "numbers the next Issue after the highest imported number" do
    runner = fake([linear(3)])

    import(runner)

    expect([runner.issues("HPRB").map { it["identifier"] },
      create_next(runner)]).to eq(
      [%w[HPRB-1 HPRB-2 HPRB-3], "HPRB-4"]
    )
  end

  it "maps the issue to the Project key in any letter case" do
    runner = fake([linear(57, team: "LI")], team: "LI", project: "SK")

    status, = run(runner, "--team", "LI", "--project", "sk")

    expect([status, runner.issue("SK-57")["title"]]).to eq([0, "Issue 57"])
  end

  it "sends Markdown to the app unchanged" do
    text = <<~MD
      - leading dash 'single' "double" `tick`

      ```ruby
      puts "$HOME $(echo hi) \\n"
      ```
      Ünïcode ✓ — done
    MD
    issues = [linear(1, title: "-x \"t\"", description: text,
      comments: [text])]
    runner = fake(issues)

    import(runner)

    stored = runner.issue("HPRB-1")
    expect([stored["title"], stored["description"]]).to eq(
      ["-x \"t\"", "#{text}\n\n#{FakeImportClis.backlink("HPRB-1")}"]
    )
    expect(runner.comment_bodies("HPRB-1")).to eq([text])
  end

  it "imports Comments between the old and the new limit" do
    texts = ["m" * 10_001, "é" * 24_999 + "\r\n"]
    runner = fake([linear(1, comments: texts)])

    status, _out, err = import(runner)

    expect([status, err]).to eq([0, ""])
    expect(runner.comment_bodies("HPRB-1").map(&:length)).to eq(
      [10_001, 25_000]
    )
  end

  it "adds Comments in creation order under the token name" do
    comments = [
      FakeImportClis.comment("third", at: "2026-01-03T00:00:00Z"),
      FakeImportClis.comment("first\r\nline", at: "2026-01-01T00:00:00Z"),
      FakeImportClis.comment("reply", at: "2026-01-02T00:00:00Z",
        parent: "x", resolved: "2026-01-09T00:00:00Z")
    ]
    runner = fake([linear(1, comments:), linear(2)])

    import(runner)

    expect(runner.comment_bodies("HPRB-1")).to eq(
      ["first\nline", "reply", "third"]
    )
    expect(runner.comment_via("HPRB-1")).to eq(["linear-import"] * 3)
    expect(runner.comment_bodies("HPRB-2")).to eq([])
  end

  it "creates a new Label once, before any Issue" do
    issues = [linear(1, labels: ["Fresh"]), linear(2, labels: ["fresh"])]
    runner = fake(issues)

    import(runner)

    expect(runner.writes_of(%w[label create])).to eq(
      [%w[hprb --json label create Fresh]]
    )
    expect(runner.writes.first.drop(2).first(2)).to eq(%w[label create])
    expect(runner.issue("HPRB-2")["labels"]).to eq(["Fresh"])
  end

  it "links, sets the parent and the PR URL as Linear has them" do
    pull = "https://github.com/o/r/pull/8"
    issues = [
      linear(1, relations: [["blocks", "HPRB-2"], ["duplicate", "HPRB-3"]],
        attachments: [[pull, "2026-01-01T00:00:00Z"]]),
      linear(2, parent: "HPRB-3"), linear(3)
    ]
    runner = fake(issues)

    import(runner)

    expect(runner.issue("HPRB-2")["parent"]).to eq("HPRB-3")
    expect(runner.issue("HPRB-1")["pr_url"]).to eq(pull)
    expect(runner.issue("HPRB-1")["links"].map { it["type"] }).to eq(
      %w[blocks duplicate_of]
    )
    expect(runner.writes.map { it.drop(2).first(2) }.first(2)).to eq(
      [%w[issue create], %w[issue update]]
    )
  end

  it "changes nothing on a second run with no change in Linear" do
    issues = [
      linear(1, labels: ["Bug"], comments: ["same", "same"],
        relations: [["blocks", "HPRB-2"]],
        attachments: [pull]),
      linear(2, parent: "HPRB-1", description: "crlf\r\nbody"), linear(4)
    ]
    runner = fake(issues)
    first = import(runner)
    after_first = [runner.state, runner.writes.size]

    second = import(runner)

    expect(first[1]).to eq(
      summary(created: 3, updated: 0, placeholders: 1, labels: 1,
        comments: 2, links: 1)
    )
    expect(after_first.last).to be > 5
    expect(runner.comment_bodies("HPRB-1")).to eq(%w[same same])
    expect([runner.state, runner.writes.size]).to eq(after_first)
    expect(second).to eq([0, summary, ""])
  end

  it "stops with one line and exit 1 when a signal ends the run" do
    runner = Object.new
    def runner.json(*) = raise(Interrupt)

    status, out, err = import(runner)

    expect([status, out, err]).to eq(
      [1, "", "import-linear: interrupted\n"]
    )
  end

  it "swaps a parent and its child on a later run" do
    runner = fake([linear(1), linear(2, parent: "HPRB-1")])
    import(runner)
    runner.replace_team_issue("HPRB", 1, linear(1, parent: "HPRB-2"))
    runner.replace_team_issue("HPRB", 2, linear(2))

    status, = import(runner)

    expect(status).to eq(0)
    expect(runner.issue("HPRB-1")["parent"]).to eq("HPRB-2")
    expect(runner.issue("HPRB-2")["parent"]).to be_nil
  end

  it "accepts the team key in any letter case on every run" do
    runner = fake([linear(1), linear(3)])
    run(runner, "--team", "hprb", "--project", "HPRB")
    after_first = runner.writes.size

    second = run(runner, "--team", "hprb", "--project", "HPRB")

    expect(runner.issue("HPRB-2")["description"]).to eq(
      "HPRB-2 does not exist in Linear."
    )
    expect(second).to eq([0, summary, ""])
    expect(runner.writes.size).to eq(after_first)
  end

  it "brings the Issues into line with Linear on a later run" do
    issues = [
      linear(1, labels: ["Bug", "Old"], comments: ["one", "gone"],
        relations: [["related", "HPRB-2"]],
        attachments: [pull]),
      linear(2, parent: "HPRB-1"), linear(3)
    ]
    runner = fake(issues)
    import(runner)
    runner.replace_team_issue(
      "HPRB", 1, linear(1, title: "Renamed", state: ["Done", "completed"],
        labels: ["Bug", "New"], comments: ["one", "added"])
    )
    runner.replace_team_issue("HPRB", 2, linear(2))
    runner.add_team_issue("HPRB", linear(6))

    status, out, = import(runner)

    one = runner.issue("HPRB-1")
    expect(status).to eq(0)
    expect([one["title"], one["status"], one["labels"], one["pr_url"]]).to eq(
      ["Renamed", "done", ["Bug", "New"], nil]
    )
    expect(runner.issue("HPRB-2")["parent"]).to be_nil
    expect(runner.comment_bodies("HPRB-1")).to eq(%w[one gone added])
    expect(runner.issue("HPRB-1")["links"].size).to eq(1)
    expect(runner.issues("HPRB").map { it["identifier"] }.last(3)).to eq(
      %w[HPRB-4 HPRB-5 HPRB-6]
    )
    expect(out).to eq(
      summary(created: 1, updated: 2, placeholders: 2, labels: 1,
        comments: 1)
    )
  end

  it "ends with the same state after a stop at any write" do
    issues = [
      linear(1, comments: ["hello"],
        attachments: [pull]),
      linear(2, parent: "HPRB-1", relations: [["blocks", "HPRB-1"]])
    ]
    clean = fake(issues).tap { import(it) }
    total = clean.writes.size

    results = (1..total).map do |stop|
      runner = fake(issues)
      runner.fail_write(stop)
      stopped = import(runner)
      runner.fail_write(nil)
      [stopped.first, import(runner).first, runner.state]
    end

    expect(total).to eq(6)
    expect(results).to eq([[1, 0, clean.state]] * total)
  end

  it "stops at once when an Issue gets another number" do
    runner = fake([linear(1), linear(2)])
    runner.bump_counter("HPRB", 5)

    status, out, err = import(runner)

    expect([status, out]).to eq([1, ""])
    expect(err).to eq(
      "import-linear: expected HPRB-1 but the app created HPRB-6\n"
    )
    expect(runner.writes.size).to eq(1)
  end

  it "stops at once when a placeholder gets another number" do
    runner = fake([linear(2)])
    runner.bump_counter("HPRB", 3)

    status, _out, err = import(runner)

    expect([status, err]).to eq(
      [1, "import-linear: expected HPRB-1 but the app created HPRB-4\n"]
    )
    expect(runner.writes.size).to eq(1)
  end

  it "prints the plan in a dry run and writes nothing" do
    owned = linear(3, title: "Newer")
    runner = fake([linear(1, labels: ["Fresh"]), linear(2), owned],
      labels: [])
    runner.seed("HPRB", 3, title: "Old", status: "ready",
      description: "Body 3\n\n#{FakeImportClis.backlink("HPRB-3")}")
    runner.seed("HPRB", 1, title: "x", description: body(1))
    runner.seed("HPRB", 2, title: "Issue 2", description: body(2))

    status, out, err = import(runner, "--dry-run")

    expect([status, err, runner.writes]).to eq([0, "", []])
    expect(out).to eq(
      "label Fresh\nupdate HPRB-1\nupdate HPRB-3\n" \
      "Dry run: nothing was written.\n" +
      summary(updated: 2, labels: 1)
    )
  end

  it "lists the creates, placeholders and warnings of a dry run" do
    upload = "https://uploads.linear.app/f.png"
    runner = fake([linear(2, attachments: [[upload, "2026-01-01T00:00:00Z"]])])

    status, out, err = import(runner, "--dry-run")

    expect(status).to eq(0)
    expect(out).to eq(
      "placeholder HPRB-1\ncreate HPRB-2 Issue 2\n" \
      "Dry run: nothing was written.\n" +
      summary(created: 1, placeholders: 1, warnings: 1)
    )
    expect(err).to eq(
      "import-linear: warning: HPRB-2 attachment is skipped: #{upload}\n"
    )
    expect(runner.writes).to eq([])
  end

  it "reports conflicts and offenders the same in a dry run" do
    runner = fake([linear(1), linear(2, title: "t" * 256)])
    runner.seed("HPRB", 1, description: "mine")

    dry = import(runner, "--dry-run")
    real = import(runner)

    expect(dry).to eq(real)
    expect(dry[0]).to eq(1)
    expect(dry[1]).to eq("")
    expect(dry[2].lines.map { it[/\Aimport-linear: (\S+)/, 1] }).to eq(
      ["HPRB-1", "HPRB-2"]
    )
    expect(runner.writes).to eq([])
  end

  it "sends only the fields that changed" do
    runner = fake([linear(1), linear(2), linear(3, labels: ["Old"])])
    import(runner)
    runner.replace_team_issue("HPRB", 1, linear(1, title: "New"))
    runner.replace_team_issue("HPRB", 2, linear(2, description: "Fresh"))
    runner.replace_team_issue(
      "HPRB", 3, linear(3, state: ["Done", "completed"], labels: ["Fresh"])
    )
    before = runner.writes.size

    import(runner)

    sent = runner.writes.drop(before).map do |argv|
      argv.map { it.start_with?("/") ? "FILE" : it }.drop(2)
    end
    expect(sent).to eq(
      [%w[label create Fresh],
        %w[issue update HPRB-1 --title New],
        %w[issue update HPRB-2 --description-file FILE],
        %w[issue update HPRB-3 --status done --add-label Fresh
          --remove-label Old]]
    )
  end

  it "plans no update line for an Issue that the run creates" do
    runner = fake([linear(1), linear(2, parent: "HPRB-1")])

    _status, out, = import(runner, "--dry-run")

    expect(out.lines.first(2)).to eq(
      ["create HPRB-1 Issue 1\n", "create HPRB-2 Issue 2\n"]
    )
    expect(out).not_to match(/^update /)
  end

  it "stops before any write for an unknown team" do
    runner = fake([linear(1)])

    status, out, err = run(runner, "--team", "NOPE", "--project", "HPRB")

    expect([status, out, runner.writes]).to eq([1, "", []])
    expect(err).to include("Team not found: NOPE")
    expect(err).to start_with("import-linear: ")
  end

  it "stops before any write for an unknown Project" do
    runner = fake([linear(1)])

    status, out, err = run(runner, "--team", "HPRB", "--project", "NOPE")

    expect([status, out, err, runner.writes]).to eq(
      [1, "", "import-linear: Project NOPE not found\n", []]
    )
  end

  it "shows the message of hprb when it is not logged in" do
    runner = fake([linear(1)])
    runner.break_hprb("hprb: not logged in; run hprb login")

    status, out, err = import(runner)

    expect([status, out, err]).to eq(
      [1, "", "import-linear: hprb failed: hprb: not logged in; " \
        "run hprb login\n"]
    )
  end

  it "shows the message of hprb when a write fails" do
    runner = fake([linear(1)])
    runner.fail_write(1)

    status, out, err = import(runner)

    expect([status, out, err]).to eq(
      [1, "", "import-linear: hprb failed: the server refused the write\n"]
    )
  end

  it "creates nothing for a team with no issues, in a real or dry run" do
    runner = fake([])

    real = import(runner)
    dry = import(runner, "--dry-run")

    expect(real).to eq([0, summary, ""])
    expect(dry).to eq([0, "Dry run: nothing was written.\n" + summary, ""])
    expect(runner.calls.size).to be > 4
    expect(runner.writes).to eq([])
  end

  it "adds the cross-team link in a run after the other team's import" do
    runner = FakeImportClis::Fake.new(
      teams: {"HPRB" => [linear(1, relations: [["related", "INF-31"]])]},
      projects: {"HPRB" => nil, "INF" => nil}
    )
    first = import(runner)
    runner.seed("INF", 31, title: "t",
      description: FakeImportClis.backlink("INF-31"))

    second = import(runner)

    expect(first[2]).to eq(
      "import-linear: warning: HPRB-1 related INF-31 is skipped: " \
      "INF-31 is not in the app\n"
    )
    expect(first[1]).to eq(summary(created: 1, warnings: 1))
    expect(second[1]).to eq(summary(links: 1))
    expect(runner.issue("HPRB-1")["links"].map { it["type"] }).to eq(
      ["related"]
    )
  end

  it "stops before any other call when hprb is older than 0.11.1" do
    runner = fake([linear(1)], version: "0.11.0")

    status, out, err = import(runner)

    expect([status, out, err]).to eq(
      [1, "", "import-linear: hprb 0.11.0 is too old; " \
        "this command needs 0.11.1 or later\n"]
    )
    expect(runner.calls).to eq([%w[hprb --json --version]])
  end

  it "compares the version as numbers" do
    statuses = %w[0.9.0 0.11.0 0.11.1 0.12.3 1.0.0 0.100.0].map do |version|
      import(fake([], version:)).first
    end

    expect(statuses).to eq([1, 1, 0, 0, 0, 0])
  end

  it "prints the help for --help and -h, and calls no CLI" do
    runner = fake([])

    long = run(runner, "--help")
    short = run(runner, "-h")

    expect(long).to eq(short)
    expect(long[0]).to eq(0)
    expect(long[1]).to include(
      "import-linear --team KEY --project KEY [--dry-run]"
    )
    expect(long[1]).to include("--dry-run")
    expect(long[1]).to include("API token")
    expect(long[1]).to include("hprb must be version 0.11.1 or later")
    expect(long[2]).to eq("")
    expect(runner.calls).to eq([])
  end

  it "prints the usage and exits 2 for a bad command line" do
    runner = fake([])
    lines = [
      [], ["--team", "HPRB"], ["--project", "HPRB"],
      ["--team", "HPRB", "--project", "HPRB", "--bogus"],
      ["--team", "HPRB", "--project", "HPRB", "extra", "more"]
    ]

    results = lines.map { run(runner, *it) }

    expect(results.map(&:first)).to eq([2] * 5)
    expect(results.map { it[1] }).to eq([""] * 5)
    expect(results.map { it[2].lines.first }).to eq(
      ["import-linear: missing --team\n", "import-linear: missing --project\n",
        "import-linear: missing --team\n",
        "import-linear: invalid option: --bogus\n",
        "import-linear: unexpected argument extra\n"]
    )
    usage = "Usage: import-linear --team KEY --project KEY [--dry-run]\n"
    expect(results.map { it[2].lines.last }).to eq([usage] * 5)
    expect(runner.calls).to eq([])
  end
end

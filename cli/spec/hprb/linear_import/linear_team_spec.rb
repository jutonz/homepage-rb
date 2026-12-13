require_relative "../../support/fake_import_clis"

RSpec.describe Hprb::LinearImport::LinearTeam do
  def issue(number, **)
    Hprb::LinearImport::LinearIssue.from_json(
      FakeImportClis.linear_issue(number, **)
    )
  end

  it "fetches every issue in number order, in batches of 50" do
    issues = (1..51).to_a.reverse.map { FakeImportClis.linear_issue(it) }
    fake = FakeImportClis::Fake.new(teams: {"HPRB" => issues})

    fetched = described_class.fetch(fake, "HPRB")

    views = fake.calls.select { it[0..2] == %w[linear issue view] }
    expect(fetched.map(&:number)).to eq((1..51).to_a)
    expect(views.map { it.grep(/\AHPRB-/).size }).to eq([50, 1])
  end

  it "asks linear for every issue of the team, archived included" do
    fake = FakeImportClis::Fake.new(
      teams: {"HPRB" => [FakeImportClis.linear_issue(1)]}
    )

    described_class.fetch(fake, "HPRB")

    expect(fake.calls.first).to eq(
      %w[linear issue query --team HPRB --limit all --include-archived
        --json]
    )
    expect(fake.calls.last).to eq(
      %w[linear issue view HPRB-1 --json --no-download
        --show-resolved-threads --no-pager]
    )
  end

  it "makes no view call for a team with no issues" do
    fake = FakeImportClis::Fake.new(teams: {"HPRB" => []})

    fetched = described_class.fetch(fake, "HPRB")

    expect([fetched, fake.calls.size]).to eq([[], 1])
  end

  it "reads the fields of an issue, with a null description as empty" do
    built = issue(
      7, title: "T", description: nil, state: ["In QA", "started"],
      labels: [" Bug ", "  "], parent: "HPRB-3", archived: true,
      trashed: true
    )

    expect(
      [built.number, built.identifier, built.title, built.description,
        built.status, built.labels, built.parent, built.url]
    ).to eq(
      [7, "HPRB-7", "T", "", "in_progress", ["Bug"], "HPRB-3",
        FakeImportClis.url("HPRB-7")]
    )
  end

  it "maps the state name apart from its type" do
    built = issue(1, state: ["In Review", "started"])

    expect(built.status).to eq("in_review")
  end

  it "reads relations from both directions" do
    built = issue(
      2, relations: [["blocks", "HPRB-3"]], inverse: [["related", "INF-9"]]
    )

    expect(built.relations.map { [it.type, it.source, it.target] }).to eq(
      [%w[blocks HPRB-2 HPRB-3], %w[related INF-9 HPRB-2]]
    )
  end

  it "sorts comments by creation time, then id, and keeps replies" do
    built = issue(
      1, comments: [
        FakeImportClis.comment("late", at: "2026-03-01T00:00:00Z", id: "a"),
        FakeImportClis.comment("tie b", at: "2026-01-01T00:00:00Z", id: "b"),
        FakeImportClis.comment("tie a", at: "2026-01-01T00:00:00Z", id: "a2",
          parent: "a", resolved: "2026-04-01T00:00:00Z")
      ]
    )

    expect(built.comments.map(&:body)).to eq(["tie a", "tie b", "late"])
  end

  it "uses the one pull request as the PR URL" do
    pull = "https://github.com/o/r/pull/9"

    built = issue(1, attachments: [[pull, "2026-01-01T00:00:00Z"]])

    expect([built.pr_url, built.warnings]).to eq([pull, []])
  end

  it "uses the newest pull request, whatever the order, and warns" do
    old = ["https://github.com/o/r/pull/1", "2026-01-01T00:00:00Z"]
    new = ["https://github.com/o/r/pull/2", "2026-02-01T00:00:00Z"]

    oldest_first = issue(1, attachments: [old, new])
    newest_first = issue(1, attachments: [new, old])

    expect(
      [oldest_first.pr_url, newest_first.pr_url, newest_first.warnings]
    ).to eq(
      [new[0], new[0],
        ["HPRB-1 has 2 pull request attachments; the newest is used"]]
    )
  end

  it "skips an upload and a GitHub URL that is not a pull request" do
    upload = "https://uploads.linear.app/ws/file.png"
    other = "https://github.com/o/r/issues/4"

    built = issue(
      3, attachments: [[upload, "2026-01-01T00:00:00Z"],
        [other, "2026-01-02T00:00:00Z"]]
    )

    expect([built.pr_url, built.warnings]).to eq(
      [nil, ["HPRB-3 attachment is skipped: #{upload}",
        "HPRB-3 attachment is skipped: #{other}"]]
    )
  end

  it "lists the pull request warning before the skipped attachments" do
    upload = "https://uploads.linear.app/f.png"
    one = ["https://github.com/o/r/pull/1", "2026-01-01T00:00:00Z"]
    two = ["https://github.com/o/r/pull/2", "2026-02-01T00:00:00Z"]

    built = issue(4, attachments: [one, [upload, "2026-03-01T00:00:00Z"], two])

    expect(built.warnings).to eq(
      ["HPRB-4 has 2 pull request attachments; the newest is used",
        "HPRB-4 attachment is skipped: #{upload}"]
    )
  end

  it "has no PR URL and no warning without attachments" do
    built = issue(1)

    expect([built.pr_url, built.warnings]).to eq([nil, []])
  end
end

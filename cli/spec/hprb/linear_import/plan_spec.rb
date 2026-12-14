require_relative "../../support/fake_import_clis"

RSpec.describe Hprb::LinearImport::Plan do
  def linear(number, **)
    FakeImportClis.linear(number, **)
  end

  def project(*issues, **)
    FakeImportClis.app_project(issues:, **)
  end

  def app_issue(number, **)
    FakeImportClis.app_issue(number, **)
  end

  def build(issues, app: project, team: "HPRB")
    described_class.build(team:, issues:, app:)
  end

  def of(plan, kind)
    plan.actions.select { it.kind == kind }
  end

  def link_row(action)
    [action.identifier, action.fields[:type], action.fields[:target]]
  end

  def backlink(identifier)
    FakeImportClis.backlink(identifier)
  end

  it "creates each issue at its number, ascending, whatever the order" do
    plan = build([linear(3), linear(1), linear(2)])

    expect(of(plan, :create).map(&:identifier)).to eq(
      %w[HPRB-1 HPRB-2 HPRB-3]
    )
    expect([of(plan, :placeholder), plan.conflicts, plan.offenders]).to eq(
      [[], [], []]
    )
    expect(plan.stop?).to be(false)
  end

  it "names the Project key, not the team key, on the Issue" do
    plan = build(
      [linear(57, team: "LI")], team: "LI",
      app: project(key: "SK")
    )

    create = of(plan, :create).last
    expect([create.identifier, create.fields[:description]]).to eq(
      ["SK-57", "Body 57\n\n#{backlink("LI-57")}"]
    )
  end

  it "fills each gap with a placeholder that names the team key" do
    plan = build(
      [linear(2, team: "LI"), linear(5, team: "LI")], team: "LI",
      app: project(key: "SK")
    )

    placeholders = of(plan, :placeholder)
    expect(placeholders.map(&:identifier)).to eq(
      %w[SK-1 SK-3 SK-4]
    )
    expect(placeholders.first.fields).to eq(
      {title: "Missing from Linear", status: "cancelled",
       description: "LI-1 does not exist in Linear."}
    )
    expect(plan.actions.map(&:identifier)).to eq(
      %w[SK-1 SK-2 SK-3 SK-4 SK-5]
    )
  end

  it "makes no placeholder for a team without gaps" do
    plan = build([linear(1), linear(2)])

    expect([of(plan, :placeholder), of(plan, :create).size]).to eq([[], 2])
  end

  it "makes no action for a team with no issues" do
    plan = build([])

    expect([plan.actions, plan.counts.values.sum]).to eq([[], 0])
  end

  it "adds the backlink as the last line, after a blank line" do
    plan = build(
      [linear(1, description: "text\nmore"), linear(2, description: ""),
        linear(3, description: nil), linear(4, description: "x\n")]
    )

    descriptions = of(plan, :create).map { it.fields[:description] }
    expect(descriptions).to eq(
      ["text\nmore\n\n#{backlink("HPRB-1")}", backlink("HPRB-2"),
        backlink("HPRB-3"), "x\n\n\n#{backlink("HPRB-4")}"]
    )
  end

  it "creates with the title, the status, the PR URL and the Labels" do
    pull = "https://github.com/o/r/pull/3"
    issue = linear(
      1, title: "T", state: ["Done", "completed"], labels: ["Bug"],
      attachments: [[pull, "2026-01-01T00:00:00Z"]]
    )

    plan = build([issue], app: project(labels: ["bug"]))

    fields = of(plan, :create).first.fields
    expect(fields.slice(:title, :status, :labels, :pr_url)).to eq(
      {title: "T", status: "done", labels: ["bug"], pr_url: pull}
    )
  end

  it "uses the owner's Label, and makes a new Label once" do
    issues = [
      linear(1, labels: ["BUG", "Feature"]),
      linear(2, labels: ["feature", " FEATURE "]), linear(3)
    ]

    plan = build(issues, app: project(labels: ["Bug"]))

    expect(of(plan, :label).map(&:identifier)).to eq(["Feature"])
    expect(of(plan, :create).map { it.fields[:labels] }).to eq(
      [%w[Bug Feature], %w[Feature], []]
    )
  end

  it "puts every Label action before the Issue actions" do
    plan = build([linear(1, labels: ["New"])])

    expect(plan.actions.map(&:kind)).to eq(%i[label create])
  end

  it "sets a parent, whether its number is lower or higher" do
    issues = [
      linear(1, parent: "HPRB-3"), linear(2),
      linear(3, parent: "HPRB-2")
    ]

    plan = build(issues)

    expect(of(plan, :parent).map { [it.identifier, it.fields[:parent]] }).to eq(
      [%w[HPRB-1 HPRB-3], %w[HPRB-3 HPRB-2]]
    )
  end

  it "warns and sets no parent for a parent in another team" do
    plan = build([linear(1, parent: "INF-3")])

    expect([of(plan, :parent), plan.warnings]).to eq(
      [[], ["HPRB-1 has parent INF-3 in another team; the parent is not set"]]
    )
  end

  it "clears the parent of an owned Issue whose parent left the team" do
    owned = app_issue(1, parent: "HPRB-2")
    issues = [linear(1, parent: "INF-3"), linear(2)]

    plan = build(issues, app: project(owned, app_issue(2)))

    expect(of(plan, :parent).map { [it.identifier, it.fields] }).to eq(
      [["HPRB-1", {parent: ""}]]
    )
    expect(plan.warnings.size).to eq(1)
  end

  it "adds, changes and clears a parent to match Linear" do
    apps = [
      app_issue(1), app_issue(2, parent: "HPRB-1"),
      app_issue(3, parent: "HPRB-1"), app_issue(4, parent: "HPRB-1")
    ]
    issues = [
      linear(1, parent: "HPRB-4"), linear(2, parent: "HPRB-1"),
      linear(3, parent: "HPRB-2"), linear(4)
    ]

    plan = build(issues, app: project(*apps))

    expect(of(plan, :parent).map { [it.identifier, it.fields[:parent]] }).to eq(
      [["HPRB-3", ""], ["HPRB-4", ""], %w[HPRB-1 HPRB-4], %w[HPRB-3 HPRB-2]]
    )
  end

  it "maps each relation type to an Issue link of its own type" do
    issues = [
      linear(
        1, relations: [
          ["blocks", "HPRB-2"], ["duplicate", "HPRB-3"],
          ["related", "HPRB-4"], ["similar", "HPRB-5"],
          ["related", "HPRB-2"]
        ]
      ),
      linear(2, inverse: [["blocks", "HPRB-1"], ["related", "HPRB-1"]]),
      linear(3), linear(4), linear(5)
    ]

    plan = build(issues)

    expect(
      of(plan, :link).map { link_row(it) }
    ).to eq(
      [%w[HPRB-1 blocks HPRB-2], %w[HPRB-1 duplicate_of HPRB-3],
        %w[HPRB-1 related HPRB-4], %w[HPRB-1 related HPRB-5],
        %w[HPRB-1 related HPRB-2]]
    )
    expect(plan.warnings).to eq([])
  end

  it "keeps the lower-numbered source of two opposite blocks" do
    issues = [
      linear(1, relations: [["blocks", "HPRB-2"]],
        inverse: [["blocks", "HPRB-2"]]),
      linear(2, relations: [["blocks", "HPRB-1"]],
        inverse: [["blocks", "HPRB-1"]])
    ]

    plan = build(issues)

    expect(of(plan, :link).map { [it.identifier, it.fields[:target]] }).to eq(
      [%w[HPRB-1 HPRB-2]]
    )
    expect(plan.warnings).to eq(
      ["HPRB-2 blocks HPRB-1 is skipped: HPRB-1 blocks HPRB-2 is kept"]
    )
  end

  it "skips a relation to another team that has no Issue, and warns" do
    issues = [linear(1, relations: [["related", "INF-31"]])]

    plan = build(issues)

    expect([of(plan, :link), plan.warnings]).to eq(
      [[], ["HPRB-1 related INF-31 is skipped: INF-31 is not in the app"]]
    )
  end

  it "links to another team's Issue, from the source of the relation" do
    issues = [
      linear(1, relations: [["blocks", "INF-31"]]),
      linear(2, inverse: [["related", "inf-9"]])
    ]
    foreign = {"INF-31" => "inf-31", "inf-9" => "inf-9"}

    plan = build(issues, app: project(foreign:))

    expect(
      of(plan, :link).map { link_row(it) }
    ).to eq(
      [%w[HPRB-1 blocks inf-31], %w[inf-9 related HPRB-2]]
    )
  end

  it "skips an Issue link that exists, in either direction" do
    owned = [
      app_issue(1, links: [["blocked_by", "HPRB-2"]]),
      app_issue(2, links: [["blocks", "HPRB-1"], ["duplicated_by", "HPRB-3"]]),
      app_issue(3, links: [["duplicate_of", "HPRB-2"]])
    ]
    issues = [
      linear(1, inverse: [["blocks", "HPRB-2"]]),
      linear(2, relations: [["blocks", "HPRB-1"]]),
      linear(3, relations: [["duplicate", "HPRB-2"]])
    ]

    plan = build(issues, app: project(*owned))

    expect(of(plan, :link)).to eq([])
  end

  it "adds an Issue link of a type that the pair does not have yet" do
    owned = [app_issue(1, links: [["blocks", "HPRB-2"]]), app_issue(2)]
    issues = [linear(1, relations: [["related", "HPRB-2"]]), linear(2)]

    plan = build(issues, app: project(*owned))

    expect(of(plan, :link).map { [it.identifier, it.fields[:type]] }).to eq(
      [%w[HPRB-1 related]]
    )
  end

  it "adds each Comment in creation order, with CRLF as LF" do
    issue = linear(
      1, comments: [
        FakeImportClis.comment("second", at: "2026-01-02T00:00:00Z"),
        FakeImportClis.comment("a\r\nb", at: "2026-01-01T00:00:00Z"),
        FakeImportClis.comment("reply", at: "2026-01-03T00:00:00Z",
          parent: "x", resolved: "2026-01-04T00:00:00Z")
      ]
    )

    plan = build([issue])

    expect(of(plan, :comment).map { [it.identifier, it.fields[:body]] }).to eq(
      [["HPRB-1", "a\nb"], ["HPRB-1", "second"], ["HPRB-1", "reply"]]
    )
  end

  it "adds only the Comments that the Issue lacks, counting repeats" do
    owned = [
      app_issue(1, comments: ["LGTM", "a\nb"]),
      app_issue(2, comments: ["LGTM"]), app_issue(3)
    ]
    issues = [
      linear(1, comments: ["LGTM", "a\r\nb"]),
      linear(2, comments: ["LGTM", "LGTM"]),
      linear(3, comments: ["LGTM", "LGTM"])
    ]

    plan = build(issues, app: project(*owned))

    expect(of(plan, :comment).map(&:identifier)).to eq(
      %w[HPRB-2 HPRB-3 HPRB-3]
    )
  end

  it "skips a blank Comment with a warning and adds the others" do
    issue = linear(1, comments: ["", "  \n ", "text"])

    plan = build([issue])

    expect(of(plan, :comment).map { it.fields[:body] }).to eq(["text"])
    expect(plan.warnings).to eq(
      ["HPRB-1 has a blank comment; it is skipped"] * 2
    )
  end

  it "passes the warnings of an issue into the plan" do
    upload = "https://uploads.linear.app/f.png"
    issue = linear(1, attachments: [[upload, "2026-01-01T00:00:00Z"]])

    plan = build([issue])

    expect(plan.warnings).to eq(["HPRB-1 attachment is skipped: #{upload}"])
  end

  it "makes no action for owned Issues that already match Linear" do
    merged = "https://github.com/o/r/pull/1"
    owned = [app_issue(1), app_issue(2, pr_url: merged)]
    issues = [
      linear(1),
      linear(2, attachments: [[merged, "2026-01-01T00:00:00Z"]])
    ]

    plan = build(issues, app: project(*owned))

    expect(plan.actions).to eq([])
    expect(plan.counts).to eq(
      {created: 0, updated: 0, placeholders: 0, labels: 0, comments: 0,
       links: 0, warnings: 0}
    )
  end

  it "updates only the fields that differ from Linear" do
    old = "https://linear.app/ws/issue/HPRB-3/old-slug"
    owned = [
      app_issue(1), app_issue(2), app_issue(3,
        description: "Body 3\n\nMigrated from Linear: #{old}"),
      app_issue(4, status: "backlog"),
      app_issue(5, labels: ["bug", "Old"]),
      app_issue(6), app_issue(7, pr_url: "https://github.com/o/r/pull/1")
    ]
    pull = "https://github.com/o/r/pull/2"
    issues = [
      linear(1, title: "New title"), linear(2, description: "Changed"),
      linear(3), linear(4),
      linear(5, labels: ["Bug", "new"]),
      linear(6, attachments: [[pull, "2026-01-01T00:00:00Z"]]), linear(7)
    ]

    plan = build(issues, app: project(*owned, labels: ["Bug", "Old", "New"]))

    expect(of(plan, :update).map { [it.identifier, it.fields] }).to eq(
      [
        ["HPRB-1", {title: "New title"}],
        ["HPRB-2", {description: "Changed\n\n#{backlink("HPRB-2")}"}],
        ["HPRB-3", {description: "Body 3\n\n#{backlink("HPRB-3")}"}],
        ["HPRB-4", {status: "ready"}],
        ["HPRB-5", {add_labels: ["New"], remove_labels: ["Old"]}],
        ["HPRB-6", {pr_url: pull}],
        ["HPRB-7", {pr_url: ""}]
      ]
    )
    expect(plan.counts[:updated]).to eq(7)
  end

  it "leaves a placeholder alone while Linear still has a gap" do
    placeholder = app_issue(
      1, title: "Missing from Linear", status: "cancelled",
      description: "HPRB-1 does not exist in Linear."
    )

    plan = build([linear(2)], app: project(placeholder, app_issue(2)))

    expect(plan.actions).to eq([])
  end

  it "updates a placeholder at a number that Linear now has" do
    placeholder = app_issue(
      1, title: "Missing from Linear", status: "cancelled",
      description: "HPRB-1 does not exist in Linear."
    )

    plan = build([linear(1)], app: project(placeholder))

    expect(of(plan, :update).map(&:identifier)).to eq(["HPRB-1"])
    expect(plan.conflicts).to eq([])
  end

  it "creates the new issues above the highest, with placeholders" do
    owned = [app_issue(1), app_issue(2)]

    plan = build(
      [linear(1), linear(2), linear(5)], app: project(*owned)
    )

    expect(plan.actions.map { [it.kind, it.identifier] }).to eq(
      [[:placeholder, "HPRB-3"], [:placeholder, "HPRB-4"],
        [:create, "HPRB-5"]]
    )
  end

  it "lists an Issue without the backlink as a conflict" do
    foreign = app_issue(1, description: "mine")

    plan = build([linear(1)], app: project(foreign))

    expect(plan.conflicts.map { it[/\A\S+/] }).to eq(["HPRB-1"])
    expect(plan.stop?).to be(true)
  end

  it "lists an Issue with the backlink of another issue as a conflict" do
    other = app_issue(1, description: backlink("HPRB-2"))

    plan = build([linear(1), linear(2)], app: project(other, app_issue(2)))

    expect(plan.conflicts.map { it[/\A\S+/] }).to eq(["HPRB-1"])
  end

  it "wants the backlink as the last line, not just anywhere" do
    inside = "#{backlink("HPRB-1")}\n\nmore text"
    outside = app_issue(1, description: inside)
    padded = app_issue(2, description: "x\n\n#{backlink("HPRB-2")}\n")

    plan = build([linear(1), linear(2)], app: project(outside, padded))

    expect(plan.conflicts.map { it[/\A\S+/] }).to eq(["HPRB-1"])
  end

  it "owns a placeholder only for the right team key and text" do
    text = "HPRB-1 does not exist in Linear."
    mine = app_issue(1, title: "Missing from Linear", description: text)
    wrong = app_issue(
      2, title: "Missing from Linear",
      description: "OTHER-2 does not exist in Linear."
    )
    edited = app_issue(
      3, title: "Mine", description: "HPRB-3 does not exist in Linear."
    )

    plan = build([linear(4)], app: project(mine, wrong, edited, app_issue(4)))

    expect(plan.conflicts.map { it[/\A\S+/] }).to eq(%w[HPRB-2 HPRB-3])
  end

  it "lists every conflict" do
    plan = build(
      [linear(1), linear(2)],
      app: project(
        app_issue(1, description: "a"), app_issue(2, description: "b")
      )
    )

    expect(plan.conflicts.size).to eq(2)
  end

  it "lists a number below the highest Issue that the Project lacks" do
    owned = [app_issue(1), app_issue(4)]

    plan = build(
      [linear(1), linear(2), linear(3), linear(4)], app: project(*owned)
    )

    expect(plan.conflicts.map { it[/\A\S+/] }).to eq(%w[HPRB-2 HPRB-3])
  end

  it "lists a number below an Issue that the owner made above the team" do
    plan = build([linear(1), linear(2)], app: project(app_issue(5)))

    expect(plan.conflicts.map { it[/\A\S+/] }).to eq(%w[HPRB-1 HPRB-2])
  end

  it "accepts a title of 255 characters and refuses 256" do
    plan = build([linear(1, title: "a" * 255), linear(2, title: "a" * 256)])

    expect(plan.offenders).to eq(
      ["HPRB-2 title has 256 characters; the limit is 255"]
    )
    expect(plan.stop?).to be(true)
  end

  it "counts a Comment body in characters, after CRLF becomes LF" do
    exact = "é" * 24_999 + "\r\n"
    over = "é" * 25_001
    issues = [
      linear(1, comments: [exact]), linear(2, comments: [over])
    ]

    plan = build(issues)

    expect(plan.offenders).to eq(
      ["HPRB-2 comment has 25001 characters; the limit is 25000"]
    )
  end

  it "accepts a Label of 50 characters and refuses 51, after strip" do
    issues = [
      linear(1, labels: [" #{"a" * 50} "]), linear(2, labels: ["b" * 51])
    ]

    plan = build(issues)

    expect(plan.offenders).to eq(
      ["Label \"#{"b" * 51}\" has 51 characters; the limit is 50"]
    )
  end

  it "lists offenders of every kind, together with conflicts" do
    issue = linear(
      1, title: "t" * 256, labels: ["l" * 51],
      comments: ["c" * 25_001]
    )

    taken = app_issue(2, description: "x")

    plan = build([issue, linear(2)], app: project(app_issue(1), taken))

    expect(plan.offenders.size).to eq(3)
    expect(plan.conflicts.map { it[/\A\S+/] }).to eq(["HPRB-2"])
    expect(plan.stop?).to be(true)
  end

  it "counts one Issue once when its title and its parent change" do
    owned = [app_issue(1, title: "Old"), app_issue(2)]
    issues = [linear(1, parent: "HPRB-2"), linear(2)]

    plan = build(issues, app: project(*owned))

    expect(of(plan, :update).map(&:identifier)).to eq(["HPRB-1"])
    expect(of(plan, :parent).map(&:identifier)).to eq(["HPRB-1"])
    expect([plan.lines, plan.counts[:updated]]).to eq(
      [["update HPRB-1"], 1]
    )
  end

  it "skips a link that only the higher-sorted end of the pair holds" do
    owned = [
      app_issue(2, project: "LI", team: "LI", links: [["related", "INF-31"]])
    ]
    issues = [linear(2, team: "LI", relations: [["related", "INF-31"]])]
    app = project(*owned, key: "LI", foreign: {"INF-31" => "INF-31"})

    plan = build(issues, team: "LI", app:)

    expect([of(plan, :link), plan.warnings]).to eq([[], []])
  end

  it "counts the planned work, placeholders apart from creates" do
    owned = [app_issue(1, title: "Old")]
    issues = [
      linear(1), linear(2, labels: ["New"], comments: ["hi", "ho"]),
      linear(4, relations: [["related", "HPRB-2"]], parent: "INF-1")
    ]

    plan = build(issues, app: project(*owned))

    expect(plan.counts).to eq(
      {created: 2, updated: 1, placeholders: 1, labels: 1, comments: 2,
       links: 1, warnings: 1}
    )
  end

  it "sends a CRLF description with LF line ends" do
    issues = [linear(1, description: "a\r\nb")]

    plan = build(issues)

    expect(of(plan, :create).first.fields[:description]).to eq(
      "a\nb\n\n#{backlink("HPRB-1")}"
    )
  end

  it "keeps the lower-numbered source of opposite blocks across teams" do
    issues = [
      linear(5, relations: [["blocks", "INF-1"]],
        inverse: [["blocks", "INF-1"]])
    ]
    foreign = {"INF-1" => "INF-1"}

    plan = build(issues, app: project(foreign:))

    expect([of(plan, :link).map { link_row(it) }, plan.warnings]).to eq(
      [[%w[INF-1 blocks HPRB-5]],
        ["HPRB-5 blocks INF-1 is skipped: INF-1 blocks HPRB-5 is kept"]]
    )
  end
end

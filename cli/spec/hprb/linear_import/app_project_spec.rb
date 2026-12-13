require_relative "../../support/fake_import_clis"

RSpec.describe Hprb::LinearImport::AppProject do
  def fake_with(projects: ["HPRB"], teams: {"HPRB" => []})
    FakeImportClis::Fake.new(
      teams:, projects: projects.to_h { [it, nil] }, labels: ["Bug"]
    )
  end

  it "finds the Project key in any letter case and returns its spelling" do
    fake = fake_with(projects: ["HPRB", "INF"])

    key = described_class.resolve_key(fake, "hprb")

    expect(key).to eq("HPRB")
  end

  it "raises for a Project key that does not exist" do
    fake = fake_with

    expect { described_class.resolve_key(fake, "NOPE") }.to raise_error(
      Hprb::LinearImport::Failure, "Project NOPE not found"
    )
  end

  it "reads the view and comments of each Issue at an imported number" do
    fake = fake_with
    fake.seed("HPRB", 1, title: "One", labels: [], description: "d")
    fake.seed("HPRB", 2, title: "Two", labels: ["Bug"], parent: "HPRB-1")
    fake.seed("HPRB", 9, title: "Beyond")
    team = [FakeImportClis.linear(1), FakeImportClis.linear(2)]

    app = described_class.fetch(fake, "HPRB", team: "HPRB", issues: team)

    expect(app.issues.keys).to eq([1, 2, 9])
    expect(
      app.issues[2].then { [it.title, it.labels, it.parent, it.comments] }
    ).to eq(["Two", ["Bug"], "HPRB-1", []])
    viewed = fake.calls.select { it.include?("view") }.map(&:last)
    expect(viewed).to eq(["HPRB-1", "HPRB-2"])
  end

  it "reads the Labels of the owner" do
    fake = fake_with

    app = described_class.fetch(fake, "HPRB", team: "HPRB", issues: [])

    expect(app.labels).to eq(["Bug"])
  end

  it "reads the Issue links of an Issue" do
    fake = fake_with
    fake.seed("HPRB", 1)
    fake.seed("HPRB", 2)
    fake.json("hprb", "--json", "issue", "link", "add", "HPRB-1", "blocks",
      "HPRB-2")
    team = [FakeImportClis.linear(1), FakeImportClis.linear(2)]

    app = described_class.fetch(fake, "HPRB", team: "HPRB", issues: team)

    expect(app.issues[2].links).to eq([["blocked_by", "HPRB-1"]])
  end

  it "maps a cross-team target to its Issue when the backlink matches" do
    fake = fake_with(
      projects: ["HPRB", "INF"], teams: {"HPRB" => [], "INF" => []}
    )
    linked = "x\n\n#{FakeImportClis.backlink("INF-31")}"
    fake.seed("INF", 31, description: linked)
    fake.seed("INF", 32, description: "no backlink")
    fake.seed("INF", 33, description: FakeImportClis.backlink("INF-99"))
    issue = FakeImportClis.linear(
      1, relations: [["related", "INF-31"], ["related", "INF-32"],
        ["related", "INF-33"], ["related", "INF-34"],
        ["related", "ZZZ-1"]]
    )

    app = described_class.fetch(fake, "HPRB", team: "HPRB", issues: [issue])

    expect(app.foreign).to eq({"INF-31" => "INF-31"})
  end

  it "maps a target of another team that only the other side names" do
    fake = fake_with(projects: ["HPRB", "inf"], teams: {"HPRB" => []})
    fake.seed("inf", 5, description: FakeImportClis.backlink("INF-5"))
    issue = FakeImportClis.linear(1, inverse: [["related", "INF-5"]])

    app = described_class.fetch(fake, "HPRB", team: "HPRB", issues: [issue])

    expect(app.foreign).to eq({"INF-5" => "inf-5"})
  end
end

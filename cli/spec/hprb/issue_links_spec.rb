require_relative "../support/harness"

RSpec.describe Hprb::IssueLinks do
  def build(entries)
    described_class.from_entries(entries, "http://x")
  end

  it "gives false, not nil, for each invalid link shape" do
    entries = [42, {"type" => 1}, {"type" => "blocks", "issue" => 1}]

    results = entries.map { described_class.valid_entry?(it) }

    expect(results).to eq([false, false, false])
  end

  it "has no lines and no entries for no links" do
    links = build([])

    expect([links.lines, links.entries]).to eq([[], []])
  end

  it "groups by type in the web order and labels each group" do
    links = build([
      Harness.link("duplicated_by", "O-1"), Harness.link("duplicate_of", "U-1"),
      Harness.link("related", "R-1"), Harness.link("blocked_by", "D-1"),
      Harness.link("blocks", "B-1"), Harness.link("blocks", "B-2")
    ])

    expect(links.lines).to eq([
      "Blocks:", "  B-1  backlog  t", "  B-2  backlog  t",
      "Blocked by:", "  D-1  backlog  t",
      "Related:", "  R-1  backlog  t",
      "Duplicate of:", "  U-1  backlog  t",
      "Duplicated by:", "  O-1  backlog  t"
    ])
  end

  it "pads the identifier and status to the widest value of all groups" do
    links = build([
      Harness.link("blocks", "A-1", status: "done", title: "one"),
      Harness.link("related", "LONG-100", status: "in_progress", title: "two")
    ])

    expect(links.lines).to eq([
      "Blocks:", "  A-1       done         one",
      "Related:", "  LONG-100  in_progress  two"
    ])
  end

  it "puts unknown types after the known ones, in first-seen order" do
    links = build([
      Harness.link("parent", "P-1"),
      Harness.link("related", "R-1"),
      Harness.link("child", "C-1"),
      Harness.link("parent", "P-2")
    ])

    expect(links.lines).to eq([
      "Related:", "  R-1  backlog  t",
      "parent:", "  P-1  backlog  t", "  P-2  backlog  t",
      "child:", "  C-1  backlog  t"
    ])
  end

  it "keeps the server order and only the known keys in the entries" do
    entry = Harness.link("related", "R-1")
    entry["id"] = 5
    entry["issue"]["id"] = 6

    links = build([entry, Harness.link("blocks", "B-1")])

    expect(links.entries).to eq([
      Harness.link("related", "R-1"),
      Harness.link("blocks", "B-1")
    ])
    expect(links.entries.first["issue"].keys).to eq(
      %w[identifier title status]
    )
  end

  it "rejects each bad shape with the unexpected-response error" do
    good = Harness.link("blocks", "A-1")
    bad = [
      nil, {}, "x", [1], [nil], [good, []],
      [good.merge("type" => 5)], [good.merge("type" => nil)],
      [good.except("type")], [good.merge("issue" => nil)],
      [good.merge("issue" => [])], [good.except("issue")]
    ]
    %w[identifier title status].each do |key|
      issue = good["issue"]
      bad += [
        [good.merge("issue" => issue.merge(key => nil))],
        [good.merge("issue" => issue.merge(key => 1))],
        [good.merge("issue" => issue.except(key))]
      ]
    end

    messages = bad.map do |entries|
      build(entries)
    rescue Hprb::Error => error
      [error.message, error.status]
    end

    expect(messages).to eq(
      [["unexpected response from http://x", 1]] * bad.size
    )
  end
end

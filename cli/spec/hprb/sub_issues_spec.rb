require_relative "../support/harness"

RSpec.describe Hprb::SubIssues do
  def build(entries)
    described_class.from_entries(entries, "http://x")
  end

  it "gives false, not nil, for each invalid sub-issue shape" do
    entries = [42, [], {"identifier" => 1, "title" => "t", "status" => "s"}]

    results = entries.map { described_class.valid_entry?(it) }

    expect(results).to eq([false, false, false])
  end

  it "has no lines and no entries for no sub-issues" do
    sub_issues = build([])

    expect([sub_issues.lines, sub_issues.entries]).to eq([[], []])
  end

  it "counts the done and cancelled sub-issues as closed" do
    sub_issues = build([
      Harness.sub_issue("A-2", status: "done", title: "Two"),
      Harness.sub_issue("A-3", status: "cancelled", title: "Three"),
      Harness.sub_issue("A-4", status: "ready", title: "Four")
    ])

    expect(sub_issues.lines).to eq([
      "Sub-issues (2 of 3 closed):",
      "  A-2  done       Two",
      "  A-3  cancelled  Three",
      "  A-4  ready      Four"
    ])
  end

  it "counts none as closed when every sub-issue is open" do
    sub_issues = build([Harness.sub_issue("A-2", status: "in_progress")])

    expect(sub_issues.lines).to eq([
      "Sub-issues (0 of 1 closed):", "  A-2  in_progress  t"
    ])
  end

  it "pads the identifier and status to the widest sub-issue" do
    sub_issues = build([
      Harness.sub_issue("A-1", status: "done", title: "one"),
      Harness.sub_issue("LONG-100", status: "in_progress", title: "two")
    ])

    expect(sub_issues.lines.drop(1)).to eq([
      "  A-1       done         one",
      "  LONG-100  in_progress  two"
    ])
  end

  it "keeps the server order and only the known keys in the entries" do
    entry = Harness.sub_issue("A-2", title: "Two").merge("id" => 5)

    sub_issues = build([entry, Harness.sub_issue("A-1")])

    expect(sub_issues.entries).to eq([
      Harness.sub_issue("A-2", title: "Two"), Harness.sub_issue("A-1")
    ])
    expect(sub_issues.entries.first.keys).to eq(%w[identifier title status])
  end

  it "rejects each bad shape with the unexpected-response error" do
    good = Harness.sub_issue("A-1")
    bad = [nil, {}, "x", [1], [nil], [[]], [good, 1], [good, []]]
    %w[identifier title status].each do |key|
      bad += [
        [good.merge(key => nil)], [good.merge(key => 1)], [good.except(key)]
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

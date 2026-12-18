require_relative "../support/harness"

RSpec.describe Hprb::IssueList do
  def issue(overrides = {})
    Parity::StubServer::BARE_ISSUE
      .slice(*Hprb::IssueView::TEXT_KEYS, "url").merge(overrides)
  end

  def build(entries)
    described_class.from_response({"issues" => entries}, "http://x")
  end

  it "pads identifier and status to the widest, in characters" do
    list = build([
      issue("identifier" => "A-1", "status" => "done", "title" => "a"),
      issue("identifier" => "Ünï-10", "status" => "in_review",
        "title" => "b"),
      issue("identifier" => "AB-2", "status" => "ready", "title" => "c")
    ])

    expect(list.lines).to eq([
      "A-1     done       a", "Ünï-10  in_review  b",
      "AB-2    ready      c"
    ])
  end

  it "says there are no issues for an empty list" do
    list = build([])

    expect([list.lines, list.to_json]).to eq(
      [["No issues."], "{\"issues\":[]}"]
    )
  end

  it "keeps only the known keys, in order, and the server's row order" do
    first = issue("identifier" => "A-2", "pr_url" => "u")
    second = issue("identifier" => "A-1")
    entries = [first, second].map do |entry|
      entry.to_a.reverse.to_h.merge("extra" => 1)
    end

    list = build(entries)

    expect(list.to_json).to eq(
      JSON.generate({"issues" => [first, second]})
    )
  end

  it "ignores links, even bad ones, and prints the seven keys" do
    good = issue("identifier" => "A-1")
    entries = [
      good.merge("links" => [Harness.link("blocks", "B-1")]),
      issue("identifier" => "A-2").merge("links" => 5)
    ]

    list = build(entries)

    expect(list.to_json).to eq(
      JSON.generate({"issues" => [good, issue("identifier" => "A-2")]})
    )
    expect(list.lines.size).to eq(2)
  end

  it "keeps each URL as sent, after the description" do
    first = issue("identifier" => "A-1", "url" => "http://a.test:3000/issues/1")
    second = issue("identifier" => "A-2", "url" => "HTTPS://B.test/issues/2")

    list = build([first, second])

    expect(list.to_json).to eq(JSON.generate({"issues" => [first, second]}))
    expect(list.to_json).to include("\"description\":\"\",\"url\":")
  end

  it "rejects each bad shape with the unexpected-response error" do
    bad = [
      {}, {"issues" => nil}, {"issues" => {}}, {"issues" => [1]},
      {"issues" => [nil]}, {"issues" => [issue, nil]},
      {"issues" => [issue("pr_url" => 5)]},
      {"issues" => [issue.except("pr_url")]},
      {"issues" => [issue.except("url")]},
      {"issues" => [issue, issue("url" => nil)]},
      {"issues" => [issue, issue("url" => "/issues/1")]}
    ]
    bad += %w[identifier title status project_key description]
      .flat_map do |key|
      [{"issues" => [issue(key => nil)]}, {"issues" => [issue(key => 1)]},
        {"issues" => [issue.except(key)]}]
    end

    messages = bad.map do |body|
      described_class.from_response(body, "http://x")
    rescue Hprb::Error => error
      [error.message, error.status]
    end

    expect(messages).to eq(
      [["unexpected response from http://x", 1]] * bad.size
    )
  end
end

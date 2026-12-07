require_relative "../support/harness"

RSpec.describe Hprb::IssueView do
  def issue(**overrides)
    {
      "identifier" => "A-1", "title" => "t", "status" => "backlog",
      "project_key" => "A", "pr_url" => nil, "description" => ""
    }.merge(overrides)
  end

  def build(entry)
    described_class.from_response({"issue" => entry}, "http://x")
  end

  it "keeps only the known keys, in the server's order" do
    entry = issue("pr_url" => "u").to_a.reverse.to_h.merge("extra" => 1)

    view = build(entry)

    expect(view.to_json).to eq(
      "{\"issue\":{\"identifier\":\"A-1\",\"title\":\"t\"," \
        "\"status\":\"backlog\",\"project_key\":\"A\",\"pr_url\":\"u\"," \
        "\"description\":\"\"}}"
    )
  end

  it "reads the identifier" do
    view = build(issue("identifier" => "A-7"))

    expect(view.identifier).to eq("A-7")
  end

  it "escapes JSON in the text fields" do
    view = build(issue("title" => "q\"\\\t"))

    expect(view.to_json).to include("\"title\":\"q\\\"\\\\\\t\"")
  end

  it "writes a null PR URL as null" do
    view = build(issue)

    expect(view.to_json).to include("\"pr_url\":null")
  end

  it "prints each line of the Markdown description" do
    view = build(issue("pr_url" => "u", "description" => "# a\n\n- b"))

    expect(view.lines).to eq(
      ["A-1  t", "Status: backlog", "PR: u", "", "# a", "", "- b"]
    )
  end

  it "leaves out the PR line and the blank line when they are empty" do
    view = build(issue)

    expect(view.lines).to eq(["A-1  t", "Status: backlog"])
  end

  it "rejects each bad shape with the unexpected-response error" do
    bad = [
      {}, {"issue" => nil}, {"issue" => []}, {"issue" => 1},
      {"issue" => issue.merge("pr_url" => 5)},
      {"issue" => issue.except("pr_url")}
    ]
    bad += %w[identifier title status project_key description]
      .flat_map do |key|
      [{"issue" => issue(key => nil)}, {"issue" => issue(key => 1)},
        {"issue" => issue.except(key)}]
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

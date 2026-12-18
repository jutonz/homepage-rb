require_relative "../support/harness"

RSpec.describe Hprb::IssueView do
  it "gives false, not nil, for an issue that is not a hash" do
    expect(described_class.valid_entry?(42)).to be(false)
  end

  def issue(**overrides)
    {
      "identifier" => "A-1", "title" => "t", "status" => "backlog",
      "project_key" => "A", "pr_url" => nil, "description" => "",
      "parent" => nil, "labels" => [], "url" => url
    }.merge(overrides)
  end

  def url
    "https://x.test/issues/1"
  end

  def url_line
    "URL: #{url}"
  end

  def build(entry)
    described_class.from_response({"issue" => entry}, "http://x")
  end

  def build_shown(links, **overrides)
    entry = issue(**overrides).merge("links" => links)
    described_class.from_show_response({"issue" => entry}, "http://x")
  end

  it "keeps only the known keys, in the server's order" do
    entry = issue("pr_url" => "u").to_a.reverse.to_h.merge("extra" => 1)

    view = build(entry)

    expect(view.to_json).to eq(
      "{\"issue\":{\"identifier\":\"A-1\",\"title\":\"t\"," \
        "\"status\":\"backlog\",\"project_key\":\"A\",\"pr_url\":\"u\"," \
        "\"description\":\"\",\"parent\":null,\"labels\":[]," \
        "\"url\":\"#{url}\"}}"
    )
  end

  it "puts the parent and the labels after the description" do
    view = build(issue("parent" => "A-9", "labels" => ["x", "y, z"]))

    expect(view.to_json).to end_with(
      "\"description\":\"\",\"parent\":\"A-9\"," \
        "\"labels\":[\"x\",\"y, z\"],\"url\":\"#{url}\"}}"
    )
    expect(view.labels).to eq(["x", "y, z"])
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

    expect(view.lines).to eq([
      "A-1  t", url_line, "Status: backlog", "PR: u", "", "# a", "", "- b"
    ])
  end

  it "leaves out the PR line and the blank line when they are empty" do
    view = build(issue)

    expect(view.lines).to eq(["A-1  t", url_line, "Status: backlog"])
  end

  it "prints the URL as the server sent it" do
    view = build(issue("url" => "HTTPS://Example.com/issues/1"))

    expect(view.lines[1]).to eq("URL: HTTPS://Example.com/issues/1")
    expect(view.to_json).to end_with(
      "\"url\":\"HTTPS://Example.com/issues/1\"}}"
    )
  end

  it "rejects each bad shape with the unexpected-response error" do
    bad = [
      {}, {"issue" => nil}, {"issue" => []}, {"issue" => 1},
      {"issue" => issue.merge("pr_url" => 5)},
      {"issue" => issue.except("pr_url")},
      {"issue" => issue.except("parent")},
      {"issue" => issue.except("labels")},
      {"issue" => issue("parent" => 5)},
      {"issue" => issue("labels" => nil)},
      {"issue" => issue("labels" => "x")},
      {"issue" => issue("labels" => ["x", 1])},
      {"issue" => issue("labels" => [nil])},
      {"issue" => issue.except("url")}, {"issue" => issue("url" => nil)}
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

  it "puts the links after the url in the JSON of a shown issue" do
    links = [Harness.link("related", "B-2"), Harness.link("blocks", "C-3")]
    links[0]["id"] = 7
    links[1]["issue"]["id"] = 8

    view = build_shown(links)

    expect(view.to_json).to eq(
      "{\"issue\":{\"identifier\":\"A-1\",\"title\":\"t\"," \
        "\"status\":\"backlog\",\"project_key\":\"A\",\"pr_url\":null," \
        "\"description\":\"\",\"parent\":null,\"labels\":[]," \
        "\"url\":\"#{url}\",\"links\":[" \
        "{\"type\":\"related\",\"issue\":{\"identifier\":\"B-2\"," \
        "\"title\":\"t\",\"status\":\"backlog\"}}," \
        "{\"type\":\"blocks\",\"issue\":{\"identifier\":\"C-3\"," \
        "\"title\":\"t\",\"status\":\"backlog\"}}]}}"
    )
  end

  it "gives an empty links array in the JSON for an issue without links" do
    view = build_shown([])

    expect(view.to_json).to end_with(
      "\"labels\":[],\"url\":\"#{url}\",\"links\":[]}}"
    )
    expect(view.lines).to eq(["A-1  t", url_line, "Status: backlog"])
  end

  it "leaves links out of the JSON of a created or updated issue" do
    entry = issue("pr_url" => "u").merge(
      "links" => [Harness.link("blocks", "B-2")]
    )

    view = build(entry)

    expect(view.to_json).to end_with(
      "\"labels\":[],\"url\":\"#{url}\"}}"
    )
    expect(view.to_json).to include("\"pr_url\":\"u\"")
    expect(view.lines).to eq(
      ["A-1  t", url_line, "Status: backlog", "PR: u"]
    )
  end

  it "ignores bad links of a created or updated issue" do
    bad = [nil, 5, {}, [1], [{"type" => 5}]]

    views = bad.map { |links| build(issue.merge("links" => links)) }

    expect(views.map(&:to_json).uniq).to eq([build(issue).to_json])
    expect(views.map(&:lines).uniq).to eq(
      [["A-1  t", url_line, "Status: backlog"]]
    )
  end

  it "prints the links between the PR line and the description" do
    links = [Harness.link("blocks", "B-2", status: "done", title: "Two")]

    view = build_shown(links, "pr_url" => "u", "description" => "# a\n- b")

    expect(view.lines).to eq([
      "A-1  t", url_line, "Status: backlog", "PR: u", "",
      "Blocks:", "  B-2  done  Two", "", "# a", "- b"
    ])
  end

  it "ends the lines with the links when the description is empty" do
    view = build_shown([Harness.link("related", "B-2", title: "Two")])

    expect(view.lines).to eq([
      "A-1  t", url_line, "Status: backlog", "", "Related:",
      "  B-2  backlog  Two"
    ])
  end

  it "goes from the status to the links when there is no PR URL" do
    view = build_shown(
      [Harness.link("related", "B-2", title: "Two")],
      "pr_url" => nil, "description" => "# a"
    )

    expect(view.lines).to eq([
      "A-1  t", url_line, "Status: backlog", "", "Related:",
      "  B-2  backlog  Two", "", "# a"
    ])
  end

  it "prints the parent and the labels after the status and the PR" do
    view = build_shown(
      [Harness.link("blocks", "B-2", status: "done", title: "Two")],
      "pr_url" => "u", "parent" => "A-9", "labels" => ["x", "y"],
      "description" => "d"
    )

    expect(view.lines).to eq([
      "A-1  t", url_line, "Status: backlog", "PR: u", "Parent: A-9",
      "Labels: x, y", "", "Blocks:", "  B-2  done  Two", "", "d"
    ])
  end

  it "prints the parent alone and the labels alone" do
    parent = build(issue("parent" => "A-9"))
    labels = build(issue("labels" => ["x"]))

    expect([parent.lines, labels.lines]).to eq([
      ["A-1  t", url_line, "Status: backlog", "Parent: A-9"],
      ["A-1  t", url_line, "Status: backlog", "Labels: x"]
    ])
  end

  it "gives the identifier, the parent and the labels as a summary" do
    both = build(issue("parent" => "A-9", "labels" => ["x", "y"]))
    parent = build(issue("parent" => "A-9"))
    labels = build(issue("labels" => ["x"]))
    neither = build(issue)

    expect([both, parent, labels, neither].map(&:summary_lines)).to eq([
      ["A-1", url_line, "Parent: A-9", "Labels: x, y"],
      ["A-1", url_line, "Parent: A-9"], ["A-1", url_line, "Labels: x"],
      ["A-1", url_line]
    ])
  end

  it "accepts an absolute HTTP or HTTPS URL with a host" do
    urls = [
      "https://app.example.test/issues/1", "http://example.test/issues/1",
      "http://localhost:3000/issues/1", "http://127.0.0.1/issues/1",
      "HTTPS://Example.com/issues/1"
    ]

    verdicts = urls.map { |value| described_class.valid_url?(value) }

    expect(verdicts).to eq([true] * urls.size)
  end

  it "gives false, not nil or an error, for a value it rejects" do
    bad = [nil, 12, 1.5, true, [], {}, "not a url", "ftp://x.test/1", "http://"]

    verdicts = bad.map { |value| described_class.valid_url?(value) }

    expect(verdicts).to eq([false] * bad.size)
  end

  it "rejects a shown issue with a bad issue or bad links" do
    bad = [
      {"issue" => issue}, {"issue" => issue.merge("links" => nil)},
      {"issue" => issue.merge("links" => {})},
      {"issue" => issue.merge("links" => [1])},
      {"issue" => issue("title" => 1).merge("links" => [])},
      {"issue" => issue.except("url").merge("links" => [])},
      {"issue" => issue("url" => "/issues/1").merge("links" => [])},
      {"issue" => issue.except("title").merge("links" => [])}
    ]

    messages = bad.map do |body|
      described_class.from_show_response(body, "http://x")
    rescue Hprb::Error => error
      [error.message, error.status]
    end

    expect(messages).to eq(
      [["unexpected response from http://x", 1]] * bad.size
    )
  end
end

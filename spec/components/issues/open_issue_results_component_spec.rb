require "rails_helper"

RSpec.describe Issues::OpenIssueResultsComponent, type: :component do
  it "renders a result link for each Issue inside a top-level frame" do
    first = build_stubbed(:issue, title: "Disk full")
    second = build_stubbed(:issue, title: "Cert expired")

    render_inline(described_class.new(issues: [first, second], query: "q"))

    links = page.all("a")
    expect(page).to have_css(
      "turbo-frame##{described_class::FRAME_ID}[target='_top']"
    )
    expect(links.map { it.text.squish }).to eq([
      "#{first.identifier} Disk full",
      "#{second.identifier} Cert expired"
    ])
    expect(links.map { it[:href] }).to eq(
      [issue_path(first), issue_path(second)]
    )
    expect(links.map { it["data-role"] }).to eq(%w[palette-result] * 2)
    expect(page).not_to have_content("No Issues match")
  end

  it "shows the empty message when a query matches nothing" do
    render_inline(described_class.new(issues: [], query: "zzz"))

    expect(page).to have_css("p", text: 'No Issues match "zzz"')
    expect(page).not_to have_css("a")
  end

  it "lists recent Issues under a heading with a relative time" do
    first = build_stubbed(
      :issue, title: "Disk full", updated_at: 2.hours.ago
    )
    second = build_stubbed(
      :issue, title: "Cert expired", updated_at: 10.seconds.ago
    )

    render_inline(described_class.new(issues: [first, second], query: ""))

    links = page.all("a")
    expect(page).to have_css("h4", text: "Recent", count: 1)
    expect(links.map { it.text.squish }).to eq([
      "#{first.identifier} Disk full about 2 hours ago",
      "#{second.identifier} Cert expired less than a minute ago"
    ])
    expect(links.map { it[:href] }).to eq(
      [issue_path(first), issue_path(second)]
    )
    expect(links.map { it["data-role"] }).to eq(%w[palette-result] * 2)
    expect(page).to have_css("a time", count: 2)
    expect(page).not_to have_content("No Issues match")
  end

  it "shows recent Issues for a nil query or only whitespace" do
    issue = build_stubbed(:issue)

    queries = [nil, "   ", "\t\n"]
    renders = queries.map do |query|
      render_inline(described_class.new(issues: [issue], query:))
      [page.has_css?("h4", text: "Recent"), page.has_css?("a time")]
    end

    expect(renders).to eq([[true, true]] * 3)
  end

  it "shows nothing for a blank query with no Issues" do
    render_inline(described_class.new(issues: [], query: ""))

    expect(page).not_to have_css("h4")
    expect(page).not_to have_css("a")
    expect(page).not_to have_content("No Issues match")
    expect(page).to have_css("turbo-frame##{described_class::FRAME_ID}")
  end

  it "shows search rows without a heading for a text query" do
    issue = build_stubbed(:issue, title: "Disk full")

    render_inline(described_class.new(issues: [issue], query: "disk"))

    expect(page).not_to have_css("h4")
    expect(page).not_to have_css("time")
    expect(page.find("a").text.squish).to eq("#{issue.identifier} Disk full")
  end

  it "treats a query of only a no-break space as a search" do
    issue = build_stubbed(:issue, title: "Disk full")

    render_inline(described_class.new(issues: [issue], query: "\u00a0"))

    expect(page).not_to have_css("h4")
    expect(page).not_to have_css("time")
    expect(page.find("a").text.squish).to eq("#{issue.identifier} Disk full")
  end

  it "shows HTML characters as text" do
    issue = build_stubbed(:issue, title: "<b>Disk</b>")

    render_inline(described_class.new(issues: [issue], query: "<i>"))

    expect(page.find("a").text.squish).to end_with("<b>Disk</b>")
    expect(page).not_to have_css("b")
  end

  it "shows the query as text in the empty message" do
    render_inline(described_class.new(issues: [], query: "<i>x</i>"))

    expect(page).to have_content('No Issues match "<i>x</i>"')
    expect(page).not_to have_css("i")
  end

  it "shows HTML characters in a recent row as text" do
    issue = build_stubbed(:issue, title: "<b>bold</b>")

    render_inline(described_class.new(issues: [issue], query: ""))

    expect(page.find("a").text.squish).to include("<b>bold</b>")
    expect(page).not_to have_css("b")
  end
end

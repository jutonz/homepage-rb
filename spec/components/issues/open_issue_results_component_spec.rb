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

  it "shows no message for a blank query" do
    render_inline(described_class.new(issues: [], query: ""))

    expect(page).not_to have_content("No Issues match")
    expect(page).to have_css("turbo-frame##{described_class::FRAME_ID}")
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
end

require "rails_helper"

RSpec.describe Issues::LinkSearchResultsComponent, type: :component do
  def render_with(issues:, type: "blocked_by", query: "q")
    issue = build_stubbed(:issue)
    render_inline(
      described_class.new(issue:, issues:, type:, query:)
    )
    issue
  end

  it "renders a button for each issue that posts the chosen type" do
    first = build_stubbed(:issue, title: "Disk full", number: 3)
    second = build_stubbed(:issue, title: "Cert expired", number: 4)
    current = render_with(issues: [first, second])

    forms = page.all("form")
    buttons = page.all("button").map { it.text.squish }
    expect(buttons).to eq([
      "#{first.identifier} Disk full #{Issue.statuses.fetch(first.status)}",
      "#{second.identifier} Cert expired #{Issue.statuses.fetch(second.status)}"
    ])
    expect(forms.map { it[:action] }).to eq([issue_links_path(current)] * 2)
    expect(forms.map { it[:method] }).to eq(%w[post post])
    expect(page.all("input[name='link[type]']", visible: :all).map {
      it[:value]
    }).to eq(%w[blocked_by blocked_by])
    expect(page.all("input[name='link[issue_id]']", visible: :all).map {
      it[:value]
    }).to eq([first.id.to_s, second.id.to_s])
    expect(page).not_to have_content("No Issues match")
  end

  it "renders each result as a palette result with a status pill" do
    done = build_stubbed(:issue, title: "Shipped", status: :done)
    render_with(issues: [done])

    button = page.find("button")
    expect(button[:"data-role"]).to eq("palette-result")
    expect(button[:class].split).to include(
      "data-active:bg-sky-100", "dark:data-active:bg-sky-950"
    )
    expect(button).to have_css("span.text-fg-muted", text: done.identifier)
    expect(button).to have_text("Done")
    expect(button).to have_no_text("Set as parent")
  end

  it "shows the empty message when a query matches nothing" do
    render_with(issues: [], query: "zzz")

    expect(page).to have_css("p", text: 'No Issues match "zzz"')
    expect(page).not_to have_css("button")
  end

  it "shows no message for an empty query" do
    render_with(issues: [], query: "")

    expect(page).not_to have_content("No Issues match")
  end
end

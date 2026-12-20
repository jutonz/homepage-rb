require "rails_helper"

RSpec.describe Issues::LinksComponent, type: :component do
  def render_with(results)
    issue = build_stubbed(:issue)
    allow(Issues::LinksQuery).to receive(:call).with(issue:)
      .and_return(results)
    render_inline(described_class.new(issue:))
    issue
  end

  it "renders a bordered card with a header, heading and no count" do
    render_with([])

    card = page.find("section#issue_links")
    expect(card[:class].split).to include(
      "rounded-lg", "border", "border-line", "bg-surface"
    )
    header = card.find("h2", text: "Links").find(:xpath, "..")
    expect(header[:class].split).to include(
      "flex", "flex-wrap", "border-b", "border-line"
    )
    expect(card.find("h2").text.squish).to eq("Links")
    expect(page).not_to have_css(
      "form, select, input[type=search], turbo-frame"
    )
  end

  it "renders an Add link button that opens the palette in link mode" do
    render_with([])

    button = page.find_button("Add link")
    expect(button[:type]).to eq("button")
    expect(button[:commandfor]).to eq("command_palette")
    expect(button[:command]).to eq("--add-link")
    expect(button[:class].split).to include("button", "button--small")
  end

  it "has no inline Link type select, search box or results frame" do
    render_with([
      build_stubbed(
        :issues_link_result,
        other_issue: build_stubbed(:issue, number: 1)
      )
    ])

    expect(page).to have_css("li", count: 1)
    expect(page).not_to have_css("form[action*='link_search']")
    expect(page).not_to have_css("select")
    expect(page).not_to have_css("input[type=search]")
    expect(page).not_to have_css("turbo-frame")
    expect(page).not_to have_css("[data-controller~='auto-submit-form']")
  end

  it "renders the rows element inside the card, after the header" do
    issue = render_with([])

    expect(page).to have_css(
      "section#issue_links > div#link_rows_issue_#{issue.id}"
    )
  end
end

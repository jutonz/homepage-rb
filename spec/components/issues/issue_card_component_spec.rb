require "rails_helper"

RSpec.describe Issues::IssueCardComponent, type: :component do
  it "carries its id on the element with the issue role" do
    issue = build_stubbed(:issue, labels: [])

    render_inline(described_class.new(issue:))

    card = page.find("[data-role=issue]")
    expect(card[:id]).to eq("card_issue_#{issue.id}")
    expect(card[:id]).to eq(described_class.target_id(issue))
  end

  it "keeps the link, drag and move attributes of a Board card" do
    project = build_stubbed(:issues_project, key: "P1")
    issue = build_stubbed(
      :issue, project:, number: 1, title: "<b>&", labels: []
    )

    render_inline(described_class.new(issue:))

    card = page.find("a[data-role=issue]")
    expect(card["data-issue-id"]).to eq(issue.id.to_s)
    expect(card["data-position-url"]).to eq(issue_position_path(issue))
    expect(card[:href]).to eq(issue_path(issue))
    expect(card[:draggable]).to eq("false")
    expect(card.text.squish).to eq("P1-1 <b>&")
    expect(card).to have_css("span.text-gray-500", text: "P1-1")
    expect(card).not_to have_css("b")
    expect(card).not_to have_css("ul")
  end

  it "shows its Labels after the title" do
    bug = build_stubbed(:issues_label, name: "Bug")
    issue = build_stubbed(:issue, labels: [bug])

    render_inline(described_class.new(issue:))

    expect(page).to have_css(
      "[data-role=issue] ul[aria-label=Labels] li", text: "Bug"
    )
  end

  it "renders outside a request with the same markup" do
    project = build_stubbed(:issues_project, key: "P1")
    issue = build_stubbed(
      :issue, project:, number: 1, title: "<b>&", labels: []
    )

    html = ApplicationController.render(
      described_class.new(issue:), layout: false
    )

    card = Capybara.string(html).find("a[data-role=issue]")
    expect(card[:id]).to eq("card_issue_#{issue.id}")
    expect(card[:href]).to eq("/issues/#{issue.to_param}")
    expect(card["data-issue-id"]).to eq(issue.id.to_s)
    expect(card["data-position-url"]).to eq(issue_position_path(issue))
    expect(card[:draggable]).to eq("false")
    expect(card.text.squish).to eq("P1-1 <b>&")
  end

  it "shows the Blocked indicator and hidden text for open blockers" do
    issue = build_stubbed(:issue, labels: [])
    blocker = build_stubbed(:issue)

    render_inline(described_class.new(issue:, blockers: [blocker]))

    card = page.find("[data-role=issue]")
    expect(card).to have_css("[data-role=blocked-indicator]")
    expect(card).to have_css(
      "[data-role=blocked-text]",
      text: ", blocked by 1 open Issue",
      visible: :all
    )
  end

  it "shows no Blocked indicator without blockers" do
    issue = build_stubbed(:issue, labels: [])

    render_inline(described_class.new(issue:))

    expect(page).to have_css("[data-role=issue]")
    expect(page).to have_no_css("[data-role=blocked-indicator]")
    expect(page).to have_no_css("[data-role=blocked-text]", visible: :all)
  end
end

require "rails_helper"

RSpec.describe Issues::LiveCardComponent, type: :component do
  it "renders the Card followed by its panel" do
    project = build_stubbed(:issues_project)
    issue = build_stubbed(:issue, project:)
    blocker = build_stubbed(:issue, project:, title: "Holder")

    render_inline(described_class.new(issue:, blockers: [blocker]))

    ids = page.all(
      "[data-role=issue], [data-role=blockers-panel]", visible: :all
    ).map { it["id"] }
    expect(ids).to eq(
      [
        Issues::IssueCardComponent.target_id(issue),
        Issues::BlockersPanelComponent.panel_id(issue)
      ]
    )
    expect(page).to have_css("[data-role=blocked-indicator]")
    expect(page).to have_css(
      "[data-role=blockers-panel]", text: "Holder", visible: :all
    )
  end

  it "renders the Card alone when no blocker is open" do
    issue = build_stubbed(:issue)

    render_inline(described_class.new(issue:, blockers: []))

    expect(page).to have_css("[data-role=issue]")
    expect(page).to have_no_css("[data-role=blocked-indicator]")
    expect(page).to have_no_css("[data-role=blockers-panel]", visible: :all)
  end
end

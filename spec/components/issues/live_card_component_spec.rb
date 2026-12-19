require "rails_helper"

RSpec.describe Issues::LiveCardComponent, type: :component do
  def top_level_ids
    page.all(
      "[data-role=issue], [data-role=blockers-panel], " \
      "[data-role=sub-issues-panel]", visible: :all
    ).map { it["id"] }
  end

  it "renders the Card followed by its Blockers panel" do
    project = build_stubbed(:issues_project)
    issue = build_stubbed(:issue, project:)
    blocker = build_stubbed(:issue, project:, title: "Holder")

    render_inline(
      described_class.new(issue:, blockers: [blocker], sub_issues: [])
    )

    expect(top_level_ids).to eq(
      [
        Issues::IssueCardComponent.target_id(issue),
        Issues::BlockersPanelComponent.panel_id(issue)
      ]
    )
    expect(page).to have_css("[data-role=blocked-indicator]")
    expect(page).to have_css(
      "[data-role=blockers-panel]", text: "Holder", visible: :all
    )
    expect(page).to have_no_css("[data-role=sub-issues-panel]", visible: :all)
  end

  it "renders the Card, the Blockers panel and the Sub-issues panel" do
    project = build_stubbed(:issues_project)
    issue = build_stubbed(:issue, project:)
    blocker = build_stubbed(:issue, project:)
    sub_issue = build_stubbed(:issue, project:, title: "Part")

    render_inline(
      described_class.new(
        issue:, blockers: [blocker], sub_issues: [sub_issue]
      )
    )

    expect(top_level_ids).to eq(
      [
        Issues::IssueCardComponent.target_id(issue),
        Issues::BlockersPanelComponent.panel_id(issue),
        Issues::SubIssuesPanelComponent.panel_id(issue)
      ]
    )
    expect(page).to have_css("[data-role=sub-issue-progress]")
    expect(page).to have_css(
      "[data-role=sub-issues-panel]", text: "Part", visible: :all
    )
  end

  it "renders the Card and the Sub-issues panel when no blocker is open" do
    project = build_stubbed(:issues_project)
    issue = build_stubbed(:issue, project:)
    sub_issue = build_stubbed(:issue, project:)

    render_inline(
      described_class.new(issue:, blockers: [], sub_issues: [sub_issue])
    )

    expect(top_level_ids).to eq(
      [
        Issues::IssueCardComponent.target_id(issue),
        Issues::SubIssuesPanelComponent.panel_id(issue)
      ]
    )
    expect(page).to have_no_css("[data-role=blockers-panel]", visible: :all)
  end

  it "renders the Card alone when no blocker is open and no Sub-issue" do
    issue = build_stubbed(:issue)

    render_inline(described_class.new(issue:, blockers: [], sub_issues: []))

    expect(top_level_ids).to eq([Issues::IssueCardComponent.target_id(issue)])
    expect(page).to have_no_css("[data-role=blocked-indicator]")
    expect(page).to have_no_css("[data-role=sub-issue-progress]")
    expect(page).to have_no_css("[data-role=blockers-panel]", visible: :all)
    expect(page).to have_no_css("[data-role=sub-issues-panel]", visible: :all)
  end
end

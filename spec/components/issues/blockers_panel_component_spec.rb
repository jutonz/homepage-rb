require "rails_helper"

RSpec.describe Issues::BlockersPanelComponent, type: :component do
  def panel = page.find("[data-role=blockers-panel]", visible: :all)

  it "is a popover headed by the Card's own identifier" do
    project = build_stubbed(:issues_project, key: "BLK")
    issue = build_stubbed(:issue, project:, number: 3)
    blocker = build_stubbed(:issue, project:, number: 9)

    render_inline(described_class.new(issue:, blockers: [blocker]))

    expect(panel["popover"]).to eq("auto")
    expect(panel["id"]).to eq("blockers_issue_#{issue.id}")
    expect(panel["data-card-panel-target"]).to eq("panel")
    expect(panel["data-card-panel-issue-id"]).to eq(issue.id.to_s)
    heading = panel.find("p", visible: :all)
    expect(heading.text(:all)).to eq("BLK-3 is blocked by")
    expect(panel["aria-labelledby"]).to eq(heading["id"])
    expect(heading["id"]).to eq("#{panel["id"]}_heading")
  end

  it "lists each blocker in the given order with its Status icon, " \
    "identifier and title" do
    project = build_stubbed(:issues_project, key: "BLK")
    issue = build_stubbed(:issue, project:, number: 1)
    ready = build_stubbed(
      :issue, project:, number: 2, title: "Second", status: :ready
    )
    review = build_stubbed(
      :issue, project:, number: 10, title: "Tenth", status: :in_review
    )

    render_inline(described_class.new(issue:, blockers: [ready, review]))

    rows = panel.all("li a", visible: :all)
    expect(rows.map { it.text(:all).squish }).to eq(
      ["BLK-2 Second", "BLK-10 Tenth"]
    )
    expect(rows.map { it["href"] }).to eq(
      [issue_path(ready), issue_path(review)]
    )
    icons = rows.map { it.find("svg", visible: :all)["data-status-icon"] }
    expect(icons).to eq(%w[ready in_review])
  end

  it "shows a blocker title with markup as plain text" do
    project = build_stubbed(:issues_project, key: "BLK")
    issue = build_stubbed(:issue, project:, number: 1)
    blocker = build_stubbed(:issue, project:, number: 2, title: "<b>&")

    render_inline(described_class.new(issue:, blockers: [blocker]))

    row = panel.find("li a", visible: :all)
    expect(row.text(:all)).to include("<b>&")
    expect(panel).not_to have_css("b", visible: :all)
  end

  it "wires hover, keys and focus loss to the panel controller" do
    project = build_stubbed(:issues_project)
    issue = build_stubbed(:issue, project:)
    blocker = build_stubbed(:issue, project:)

    render_inline(described_class.new(issue:, blockers: [blocker]))

    expect(panel["data-action"].split).to eq(
      %w[
        mouseenter->card-panel#keep mouseleave->card-panel#hideSoon
        keydown->card-panel#navigate focusout->card-panel#leave
      ]
    )
    expect(panel["data-ctrl-navigation"]).to eq("")
    expect(panel[:class].split).to include(
      "m-0", "w-72", "max-w-[calc(100vw-1rem)]", "max-h-72", "overflow-y-auto",
      "[position-area:bottom_span-right]",
      "[position-try-fallbacks:flip-block,flip-inline,flip-block_flip-inline]"
    )
  end

  it "renders nothing for an empty blocker list" do
    issue = build_stubbed(:issue)

    render_inline(described_class.new(issue:, blockers: []))

    expect(page).not_to have_css("[data-role=blockers-panel]", visible: :all)
    expect(rendered_content).to eq("")
  end
end

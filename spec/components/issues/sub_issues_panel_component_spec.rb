require "rails_helper"

RSpec.describe Issues::SubIssuesPanelComponent, type: :component do
  def panel = page.find("[data-role=sub-issues-panel]", visible: :all)

  it "is a popover headed by the Parent's identifier and the count" do
    project = build_stubbed(:issues_project, key: "SUB")
    issue = build_stubbed(:issue, project:, number: 3)
    done = build_stubbed(:issue, project:, number: 4, status: :done)
    open = build_stubbed(:issue, project:, number: 5)

    render_inline(described_class.new(issue:, sub_issues: [done, open]))

    expect(panel["popover"]).to eq("auto")
    expect(panel["role"]).to eq("group")
    expect(panel["id"]).to eq("sub_issues_panel_issue_#{issue.id}")
    expect(panel["id"]).to eq(described_class.panel_id(issue))
    expect(panel["data-card-panel-target"]).to eq("panel")
    expect(panel["data-card-panel-issue-id"]).to eq(issue.id.to_s)
    heading = panel.find("p", visible: :all)
    expect(heading.text(:all).squish).to eq("SUB-3 Sub-issues 1 of 2 closed")
    expect(panel["aria-labelledby"]).to eq(heading["id"])
    expect(heading["id"]).to eq("#{panel["id"]}_heading")
  end

  it "counts every Sub-issue as closed in the heading when all are" do
    project = build_stubbed(:issues_project)
    issue = build_stubbed(:issue, project:)
    done = build_stubbed(:issue, project:, status: :done)
    cancelled = build_stubbed(:issue, project:, status: :cancelled)

    render_inline(described_class.new(issue:, sub_issues: [done, cancelled]))

    heading = panel.find("p", visible: :all)
    expect(heading.text(:all)).to include("2 of 2 closed")
  end

  it "lists every Sub-issue, closed ones too, sorted by number" do
    project = build_stubbed(:issues_project, key: "SUB")
    issue = build_stubbed(:issue, project:, number: 1)
    tenth = build_stubbed(
      :issue, project:, number: 10, title: "Tenth", status: :in_review
    )
    second = build_stubbed(
      :issue, project:, number: 2, title: "Second", status: :done
    )
    third = build_stubbed(
      :issue, project:, number: 3, title: "Third", status: :cancelled
    )

    render_inline(
      described_class.new(issue:, sub_issues: [tenth, third, second])
    )

    rows = panel.all("li a", visible: :all)
    expect(rows.map { it.text(:all).squish }).to eq(
      ["SUB-2 Second", "SUB-3 Third", "SUB-10 Tenth"]
    )
    icons = rows.map { it.find("svg", visible: :all)["data-status-icon"] }
    expect(icons).to eq(%w[done cancelled in_review])
  end

  it "links each row to its Sub-issue's page" do
    project = build_stubbed(:issues_project)
    issue = build_stubbed(:issue, project:)
    first = build_stubbed(:issue, project:, number: 2)
    second = build_stubbed(:issue, project:, number: 3)

    render_inline(described_class.new(issue:, sub_issues: [first, second]))

    hrefs = panel.all("li a", visible: :all).map { it["href"] }
    expect(hrefs).to eq([issue_path(first), issue_path(second)])
  end

  it "mutes and strikes the title of a closed Sub-issue only" do
    project = build_stubbed(:issues_project)
    issue = build_stubbed(:issue, project:)
    done = build_stubbed(:issue, project:, number: 2, title: "Done one",
      status: :done)
    cancelled = build_stubbed(:issue, project:, number: 3,
      title: "Cancelled one", status: :cancelled)
    open = build_stubbed(:issue, project:, number: 4, title: "Open one")

    render_inline(
      described_class.new(issue:, sub_issues: [done, cancelled, open])
    )

    classes = %w[Done Cancelled Open].map do
      panel.find("span", text: "#{it} one", visible: :all)[:class].split
    end
    expect(classes[0]).to include("text-fg-muted", "line-through")
    expect(classes[1]).to include("text-fg-muted", "line-through")
    expect(classes[2]).to include("min-w-0", "break-words")
    expect(classes[0]).to include("min-w-0", "break-words")
    expect(classes[2]).not_to include("text-fg-muted", "line-through")
  end

  it "shows a Sub-issue title with markup as plain text" do
    project = build_stubbed(:issues_project)
    issue = build_stubbed(:issue, project:)
    sub_issue = build_stubbed(:issue, project:, number: 2, title: "<b>&")

    render_inline(described_class.new(issue:, sub_issues: [sub_issue]))

    expect(panel.find("li a", visible: :all).text(:all)).to include("<b>&")
    expect(panel).not_to have_css("b", visible: :all)
  end

  it "wires hover, keys and focus loss to the panel controller" do
    project = build_stubbed(:issues_project)
    issue = build_stubbed(:issue, project:)
    sub_issue = build_stubbed(:issue, project:)

    render_inline(described_class.new(issue:, sub_issues: [sub_issue]))

    expect(panel["data-action"].split).to eq(
      %w[
        mouseenter->card-panel#keep mouseleave->card-panel#hideSoon
        keydown->card-panel#navigate focusout->card-panel#leave
      ]
    )
    expect(panel["data-ctrl-navigation"]).to eq("")
  end

  it "renders nothing without Sub-issues" do
    issue = build_stubbed(:issue)

    render_inline(described_class.new(issue:, sub_issues: []))

    expect(page).not_to have_css("[data-role=sub-issues-panel]", visible: :all)
    expect(rendered_content).to eq("")
  end
end

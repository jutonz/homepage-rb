require "rails_helper"

RSpec.describe Issues::SubIssueProgressComponent, type: :component do
  def ring = page.find("[data-role=sub-issue-progress]")

  def arcs = page.all("[data-role=sub-issue-progress-arc]", visible: :all)

  def render_ring(statuses)
    issue = build_stubbed(:issue)
    sub_issues = statuses.map do
      build_stubbed(:issue, status: it, project: issue.project)
    end
    render_inline(described_class.new(issue:, sub_issues:))
    issue
  end

  it "draws a 16px ring with no number, hidden from readers" do
    render_ring(%w[done backlog])

    svg = ring.find("svg")
    expect(svg["viewbox"]).to eq("0 0 16 16")
    expect(svg["aria-hidden"]).to eq("true")
    expect(svg[:class].split).to include("size-4", "shrink-0", "-rotate-90")
    expect(ring.text.squish).to eq("")
    expect(ring).not_to have_css("a, button, [tabindex]")
    circles = svg.all("circle")
    expect(circles.size).to eq(2)
    expect(circles.first[:class]).to eq("stroke-track")
    expect(circles.first["r"]).to eq("6")
    expect(circles.first["stroke-width"]).to eq("2.5")
  end

  it "sits inline before the identifier like the Blocked indicator" do
    render_ring(%w[done])

    expect(ring.tag_name).to eq("span")
    expect(ring[:class].split).to include(
      "inline-flex", "mr-1", "align-[-0.12em]", "cursor-pointer"
    )
  end

  it "draws a green arc in light and dark themes" do
    render_ring(%w[done backlog])

    expect(arcs.first[:class].split).to eq(
      %w[stroke-green-600 dark:stroke-green-400]
    )
  end

  it "draws no arc when no Sub-issue is closed" do
    render_ring(%w[backlog in_progress in_review ready])

    expect(ring).to have_css("circle", count: 1)
    expect(arcs).to be_empty
  end

  it "draws half the ring for 1 of 2 closed" do
    render_ring(%w[done backlog])

    expect(arcs.sole["stroke-dasharray"]).to eq("18.85 37.699")
  end

  it "counts Done and Cancelled together for 3 of 5 closed" do
    render_ring(%w[done cancelled done in_review backlog])

    expect(arcs.sole["stroke-dasharray"]).to eq("22.619 37.699")
  end

  it "counts a Cancelled Sub-issue the same as a Done one" do
    render_ring(%w[cancelled backlog])

    expect(arcs.sole["stroke-dasharray"]).to eq("18.85 37.699")
  end

  it "counts In Review and In Progress as open" do
    render_ring(%w[in_review in_progress done])

    expect(arcs.sole["stroke-dasharray"]).to eq("12.566 37.699")
  end

  it "draws the full ring when every Sub-issue is Done" do
    render_ring(%w[done done])

    expect(arcs.sole["stroke-dasharray"]).to eq("37.699 37.699")
  end

  it "draws the full ring when every Sub-issue is Cancelled" do
    render_ring(%w[cancelled cancelled])

    expect(arcs.sole["stroke-dasharray"]).to eq("37.699 37.699")
  end

  it "draws the full ring when Sub-issues are Done or Cancelled" do
    render_ring(%w[done cancelled])

    expect(arcs.sole["stroke-dasharray"]).to eq("37.699 37.699")
  end

  it "wires hover and click to the panel controller and names its panel" do
    issue = render_ring(%w[done])

    expect(ring["data-action"].split).to eq(
      %w[
        mouseenter->card-panel#show mouseleave->card-panel#hideSoon
        click->card-panel#pin
      ]
    )
    expect(ring["data-card-panel-id-param"]).to eq(
      Issues::SubIssuesPanelComponent.panel_id(issue)
    )
    expect(ring["data-card-panel-id-param"]).to eq(
      "sub_issues_panel_issue_#{issue.id}"
    )
  end

  it "renders nothing without Sub-issues" do
    issue = build_stubbed(:issue)

    render_inline(described_class.new(issue:, sub_issues: []))

    expect(page).not_to have_css("[data-role=sub-issue-progress]")
    expect(rendered_content).to eq("")
  end
end

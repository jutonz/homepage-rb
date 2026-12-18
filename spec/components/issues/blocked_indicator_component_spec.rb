require "rails_helper"

RSpec.describe Issues::BlockedIndicatorComponent, type: :component do
  def indicator = page.find("[data-role=blocked-indicator]")

  it "draws the red octagon at Status icon size, hidden from readers" do
    issue = build_stubbed(:issue)
    blocker = build_stubbed(:issue, project: issue.project)

    render_inline(described_class.new(issue:, blockers: [blocker]))

    svg = indicator.find("svg")
    attributes = svg.native.attribute_nodes.to_h { [it.name, it.value] }
    expect(attributes).to include(
      "viewbox" => "0 0 16 16", "fill" => "none", "stroke" => "currentColor",
      "stroke-width" => "1.5", "stroke-linejoin" => "round",
      "aria-hidden" => "true"
    )
    expect(svg[:class].split).to include("size-4", "shrink-0")
    expect(svg[:class].split).to include(
      "text-red-600", "dark:text-red-500"
    )
    expect(svg[:class]).not_to include("amber")
    paths = svg.all("path").map do |path|
      path.native.attribute_nodes.to_h { [it.name, it.value] }
    end
    expect(paths).to eq(
      [
        {"d" => "M5.5 1.75h5l3.75 3.75v5l-3.75 3.75h-5L1.75 10.5v-5Z"},
        {"d" => "M5 8h6", "stroke-linecap" => "round"}
      ]
    )
    expect(indicator.text.squish).to eq("")
  end

  it "sits inline and centred on the identifier, with no focus target" do
    issue = build_stubbed(:issue)
    blocker = build_stubbed(:issue, project: issue.project)

    render_inline(described_class.new(issue:, blockers: [blocker]))

    expect(indicator.tag_name).to eq("span")
    expect(indicator[:class].split).to include(
      "inline-flex", "mr-1", "align-[-0.12em]", "text-red-600",
      "dark:text-red-500", "cursor-pointer"
    )
    expect(indicator[:class]).not_to include("amber")
    expect(indicator).not_to have_css("a, button, [tabindex]")
    expect(indicator["tabindex"]).to be_nil
  end

  it "wires hover and click to the panel controller and names its panel" do
    issue = build_stubbed(:issue)
    blocker = build_stubbed(:issue, project: issue.project)

    render_inline(described_class.new(issue:, blockers: [blocker]))

    expect(indicator["data-action"].split).to eq(
      %w[
        mouseenter->blockers-panel#show mouseleave->blockers-panel#hideSoon
        click->blockers-panel#pin
      ]
    )
    expect(indicator["data-blockers-panel-id-param"]).to eq(
      Issues::BlockersPanelComponent.panel_id(issue)
    )
    expect(indicator["data-blockers-panel-id-param"]).to eq(
      "blockers_issue_#{issue.id}"
    )
  end

  it "renders nothing for an empty blocker list" do
    issue = build_stubbed(:issue)

    render_inline(described_class.new(issue:, blockers: []))

    expect(page).not_to have_css("[data-role=blocked-indicator]")
    expect(rendered_content).to eq("")
  end
end

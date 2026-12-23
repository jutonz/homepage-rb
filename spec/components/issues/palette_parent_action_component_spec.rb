require "rails_helper"

RSpec.describe Issues::PaletteParentActionComponent, type: :component do
  it "offers Add parent for an Issue with no parent" do
    issue = build_stubbed(:issue, parent: nil)

    render_inline(described_class.new(issue:))

    button = page.find("button", visible: :all)
    expect(button[:id]).to eq(described_class.target_id(issue))
    expect(button[:command]).to eq("--add-parent")
    expect(button["data-palette-action"]).to eq("Add parent")
    expect(button.text(:all)).to eq("Add parent")
  end

  it "offers Change parent for an Issue with a parent" do
    parent = build_stubbed(:issue)
    issue = build_stubbed(:issue, parent:)

    render_inline(described_class.new(issue:))

    button = page.find("button", visible: :all)
    expect(button["data-palette-action"]).to eq("Change parent")
    expect(button.text(:all)).to eq("Change parent")
  end

  it "names the ids for the action and the chip" do
    issue = build_stubbed(:issue)

    expect(described_class.target_id(issue))
      .to eq("palette_parent_action_issue_#{issue.id}")
    expect(described_class.chip_id(issue))
      .to eq("palette_parent_chip_issue_#{issue.id}")
  end
end

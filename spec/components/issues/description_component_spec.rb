require "rails_helper"

RSpec.describe Issues::DescriptionComponent, type: :component do
  it "wraps the rendered Markdown in a block with its id" do
    issue = build_stubbed(:issue, description: "# Heading")

    render_inline(described_class.new(issue:))

    block = page.find("div:not(.prose)")
    expect(block[:id]).to eq("description_issue_#{issue.id}")
    expect(block[:id]).to eq(described_class.target_id(issue))
    expect(block).to have_css(".prose h1", text: "Heading")
  end

  it "renders an empty block for a blank description" do
    issue = build_stubbed(:issue, description: "")

    render_inline(described_class.new(issue:))

    block = page.find("div")
    expect(block[:id]).to eq("description_issue_#{issue.id}")
    expect(block).not_to have_css(".prose")
    expect(block.text.strip).to eq("")
  end

  it "renders an empty block for a whitespace only description" do
    issue = build_stubbed(:issue, description: "  \n ")

    render_inline(described_class.new(issue:))

    block = page.find("div")
    expect(block[:id]).to eq("description_issue_#{issue.id}")
    expect(block).not_to have_css(".prose")
    expect(block.text.strip).to eq("")
  end

  it "renders outside a request with the same id" do
    issue = create(:issue, description: "Body text")

    html = ApplicationController.render(
      described_class.new(issue:), layout: false
    )

    block = Capybara.string(html).find("div:not(.prose)")
    expect(block[:id]).to eq("description_issue_#{issue.id}")
    expect(block).to have_css(".prose", text: "Body text")
  end
end

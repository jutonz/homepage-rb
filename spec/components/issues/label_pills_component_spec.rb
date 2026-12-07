require "rails_helper"

RSpec.describe Issues::LabelPillsComponent, type: :component do
  it "renders one gray pill per label in a named list" do
    labels = [
      build_stubbed(:issues_label, name: "Bug"),
      build_stubbed(:issues_label, name: "UI")
    ]

    render_inline(described_class.new(labels:))

    expect(page).to have_css("ul[aria-label='Labels'] li", count: 2)
    expect(page.all("li").map { it.text.squish }).to eq(%w[Bug UI])
    expect(page).to have_css("li span.bg-gray-100", count: 2)
  end

  it "renders nothing without labels" do
    render_inline(described_class.new(labels: []))

    expect(page).not_to have_css("ul")
    expect(page.text.strip).to be_empty
  end

  it "escapes the label name" do
    label = build_stubbed(:issues_label, name: "<b>\"x\"&")

    render_inline(described_class.new(labels: [label]))

    expect(page).to have_css("li", text: "<b>\"x\"&")
    expect(page).not_to have_css("li b")
  end
end

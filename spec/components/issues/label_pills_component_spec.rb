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
    expect(page).to have_css("li span.bg-surface-strong", count: 2)
  end

  it "renders each pill in the color of its label" do
    labels = [
      build_stubbed(:issues_label, name: "Bug", color: "red"),
      build_stubbed(:issues_label, name: "UI", color: "teal")
    ]

    render_inline(described_class.new(labels:))

    expect(page).to have_css("li span.text-red-800", text: "Bug")
    expect(page).to have_css("li span.text-teal-800", text: "UI")
  end

  it "renders the small size as a tight, capped list of small pills" do
    labels = [build_stubbed(:issues_label, name: "Bug")]

    render_inline(described_class.new(labels:, size: :small))

    list = page.find("ul[aria-label='Labels']")
    expect(list[:class].split).to include("gap-1", "mt-2")
    expect(list[:class].split).not_to include("gap-2")
    expect(list.find("li")[:class].split).to include("max-w-full")
    expect(list).to have_css("li span.text-xs.px-2.py-0\\.5", text: "Bug")
  end

  it "renders the medium size with an 8px gap and no top margin" do
    labels = [build_stubbed(:issues_label, name: "Bug")]

    render_inline(described_class.new(labels:))

    list = page.find("ul[aria-label='Labels']")
    expect(list[:class].split).to include("gap-2")
    expect(list[:class].split).not_to include("mt-2", "gap-1")
    expect(list).to have_css("li span.text-sm.px-3.py-1", text: "Bug")
    expect(list).not_to have_css("span.truncate")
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

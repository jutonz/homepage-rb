require "rails_helper"

RSpec.describe Issues::LabelPillComponent, type: :component do
  it "renders the name in a medium pill by default" do
    label = build_stubbed(:issues_label, name: "Bug")

    render_inline(described_class.new(label:))

    expect(page).to have_css("span.px-3.py-1.text-sm", text: "Bug")
    expect(page).to have_no_css("span.truncate")
  end

  it "renders a small pill that truncates" do
    label = build_stubbed(:issues_label, name: "Bug")

    render_inline(described_class.new(label:, size: :small))

    expect(page).to have_css("span.px-2.text-xs span.truncate", text: "Bug")
  end

  it "renders each Label color in the pill of that color" do
    classes = {
      "gray" => "bg-surface-strong",
      "blue" => "bg-blue-100",
      "green" => "bg-green-100",
      "red" => "bg-red-100",
      "purple" => "bg-purple-100",
      "teal" => "bg-teal-100"
    }

    rendered = classes.keys.map do |color|
      label = build_stubbed(:issues_label, color:)
      render_inline(described_class.new(label:))
      [color, page.find("span")[:class].split.include?(classes[color])]
    end

    expect(rendered).to all(satisfy { |_color, matches| matches })
    expect(rendered.map(&:first)).to eq(classes.keys)
  end

  it "renders a purple label reset to gray in the default gray" do
    label = build_stubbed(:issues_label, name: "Bug", color: "purple")
    label.color = "gray"

    render_inline(described_class.new(label:))

    expect(page).to have_css("span.bg-surface-strong", text: "Bug")
    expect(page).to have_no_css("span.bg-purple-100")
  end

  it "escapes the name" do
    label = build_stubbed(:issues_label, name: "<b>&")

    render_inline(described_class.new(label:))

    expect(page).to have_css("span", text: "<b>&")
    expect(page).to have_no_css("b")
  end
end

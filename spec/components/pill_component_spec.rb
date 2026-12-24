require "rails_helper"

RSpec.describe PillComponent, type: :component do
  it "renders text with default blue color" do
    component = described_class.new(text: "5 items")
    render_inline(component)

    expect(page).to have_css(
      "span.bg-blue-100.text-blue-800",
      text: "5 items"
    )
  end

  it "lists the eighteen colors in spectrum order" do
    expect(described_class::COLOR_CLASSES.keys).to eq(
      %i[
        gray red orange amber yellow lime green emerald teal cyan sky blue
        indigo violet purple fuchsia pink rose
      ]
    )
  end

  it "gives every color but gray the light and dark pair of its hue" do
    hues = described_class::COLOR_CLASSES.keys - [:gray]

    pairs = hues.map do |color|
      render_inline(described_class.new(text: "x", color:))
      classes = page.find("span")[:class].split
      [color, classes.grep(/-(100|800|900|200)\z/)]
    end

    expect(pairs).to eq(
      hues.map do |color|
        [
          color,
          [
            "bg-#{color}-100", "text-#{color}-800",
            "dark:bg-#{color}-900", "dark:text-#{color}-200"
          ]
        ]
      end
    )
  end

  it "keeps the class strings of the six original colors" do
    original = %i[gray blue green red purple teal].to_h do |color|
      [color, described_class::COLOR_CLASSES.fetch(color)]
    end

    expect(original).to eq(
      gray: "bg-surface-strong text-fg-soft",
      blue: "bg-blue-100 text-blue-800 dark:bg-blue-900 dark:text-blue-200",
      green:
        "bg-green-100 text-green-800 dark:bg-green-900 dark:text-green-200",
      red: "bg-red-100 text-red-800 dark:bg-red-900 dark:text-red-200",
      purple:
        "bg-purple-100 text-purple-800 " \
          "dark:bg-purple-900 dark:text-purple-200",
      teal: "bg-teal-100 text-teal-800 dark:bg-teal-900 dark:text-teal-200"
    )
  end

  it "raises error for unsupported color" do
    expect {
      described_class.new(text: "unknown", color: :asdf)
    }.to raise_error(KeyError, "key not found: :asdf")
  end

  it "renders at the medium size with bare text by default" do
    render_inline(described_class.new(text: "plain"))

    pill = page.find("span.rounded-full")
    expect(pill[:class].split).to include("px-3", "py-1", "text-sm")
    expect(pill[:class].split).not_to include("text-xs", "max-w-full")
    expect(pill).not_to have_css("span.truncate")
    expect(pill.text.squish).to eq("plain")
  end

  it "renders the same output for an explicit medium size" do
    render_inline(described_class.new(text: "plain"))
    default_html = rendered_content

    render_inline(described_class.new(text: "plain", size: :medium))

    expect(rendered_content).to eq(default_html)
    expect(page).to have_css("span.rounded-full.px-3.py-1.text-sm")
  end

  it "renders the small size tight, capped, with truncating text" do
    render_inline(described_class.new(text: "tiny", size: :small))

    pill = page.find("span.rounded-full")
    expect(pill[:class].split).to include(
      "px-2", "py-0.5", "text-xs", "max-w-full"
    )
    expect(pill[:class].split).not_to include("px-3", "py-1", "text-sm")
    expect(pill).to have_css("span.truncate", text: "tiny")
  end

  it "raises error for unsupported size" do
    expect {
      described_class.new(text: "huge", size: :huge)
    }.to raise_error(KeyError, "key not found: :huge")
  end

  it "renders actions inside the pill after the text" do
    component = described_class.new(text: "hello")
    render_inline(component) do |c|
      c.with_action { "<span>X</span>".html_safe }
    end

    expect(page).to have_css("span", text: "hello")
    expect(page).to have_css("span span", text: "X")
  end

  it "renders an icon before the text" do
    component = described_class.new(text: "hello")
    render_inline(component) do |c|
      c.with_icon { "<i data-role=icon></i>".html_safe }
    end

    pill = page.find("span.rounded-full")
    expect(pill).to have_css("span.-ml-1[class~='mr-1.5'] i[data-role=icon]")
    expect(pill.text.squish).to eq("hello")
    before_text = pill.native.xpath(
      "span[contains(@class, '-ml-1')]" \
      "/following-sibling::text()[contains(., 'hello')]"
    )
    expect(before_text).not_to be_empty
  end

  it "renders no icon wrapper without an icon" do
    component = described_class.new(text: "hello")

    render_inline(component)

    expect(page).to have_css("span.rounded-full", text: "hello")
    expect(page).not_to have_css("span.-ml-1")
  end
end

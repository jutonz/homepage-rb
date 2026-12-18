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

  it "renders text with green color" do
    component = described_class.new(text: "3 tags", color: :green)
    render_inline(component)

    expect(page).to have_css(
      "span.bg-green-100.text-green-800",
      text: "3 tags"
    )
  end

  it "renders text with purple color" do
    component = described_class.new(
      text: "subject",
      color: :purple
    )
    render_inline(component)

    expect(page).to have_css(
      "span.bg-purple-100.text-purple-800",
      text: "subject"
    )
  end

  it "adds a dark tint to each accent color" do
    tints = %i[blue green red purple teal].map do |color|
      render_inline(described_class.new(text: "x", color:))
      page.find("span")[:class].split.grep(/\Adark:/)
    end

    expect(tints).to eq(
      %i[blue green red purple teal].map do |color|
        ["dark:bg-#{color}-900", "dark:text-#{color}-200"]
      end
    )
  end

  it "renders text with gray color" do
    component = described_class.new(text: "neutral", color: :gray)
    render_inline(component)

    expect(page).to have_css(
      "span.bg-surface-strong.text-fg-soft",
      text: "neutral"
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

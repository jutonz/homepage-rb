require "rails_helper"

RSpec.describe Galleries::TagPillComponent, type: :component do
  it "renders the tag's display name" do
    tag = build_stubbed(:galleries_tag, name: "Nature")
    render_inline(described_class.new(tag:))

    expect(page).to have_text(tag.display_name)
  end

  it "renders with gray styling for none classification" do
    tag = build_stubbed(:galleries_tag)
    render_inline(described_class.new(tag:))

    expect(page).to have_css(
      "span.bg-surface-strong.text-fg-soft"
    )
  end

  it "renders with purple styling for subject classification" do
    tag = build_stubbed(
      :galleries_tag,
      classification: :subject
    )
    render_inline(described_class.new(tag:))

    expect(page).to have_css(
      "span.bg-purple-100.text-purple-800"
    )
  end

  it "renders actions inside the pill after the display name" do
    tag = build_stubbed(:galleries_tag, name: "Nature")
    component = described_class.new(tag:)
    render_inline(component) do |c|
      c.with_action { "<button>×</button>".html_safe }
    end

    expect(page).to have_css("span", text: tag.display_name)
    expect(page).to have_button("×")
  end

  it "links the display name to the tag page" do
    tag = build_stubbed(:galleries_tag, name: "Nature")
    render_inline(described_class.new(tag:))

    expect(page).to have_link(
      tag.display_name,
      href: gallery_tag_path(tag.gallery, tag)
    )
  end

  it "renders with red styling for system classification" do
    tag = build_stubbed(
      :galleries_tag,
      classification: :system
    )
    render_inline(described_class.new(tag:))

    expect(page).to have_css(
      "span.bg-red-100.text-red-800"
    )
  end

  it "renders with teal styling for artist classification" do
    tag = build_stubbed(
      :galleries_tag,
      classification: :artist
    )
    render_inline(described_class.new(tag:))

    expect(page).to have_css(
      "span.bg-teal-100.text-teal-800"
    )
  end

  it "renders actions inside the pill after the display name" do
    tag = build_stubbed(:galleries_tag, name: "Nature")
    component = described_class.new(tag:)
    render_inline(component) do |c|
      c.with_action { "<button>×</button>".html_safe }
    end

    expect(page).to have_css("span", text: tag.display_name)
    expect(page).to have_button("×")
  end
end

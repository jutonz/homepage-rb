require "rails_helper"

RSpec.describe Galleries::TagSearches::FormComponent, type: :component do
  it "submits to the supplied search path" do
    tag_search = build_stubbed(:galleries_tag_search, :with_image)
    search_path = gallery_image_tag_search_path(
      tag_search.gallery, tag_search.image
    )
    component = described_class.new(tag_search:, search_path:)

    render_inline(component)

    expect(page).to have_css("turbo-frame#tag-search-form")
    expect(page).to have_css("form[action='#{search_path}'][method='get']")
    expect(page).to have_field("Tag search query")
    expect(page).to have_button("Search")
  end

  it "sends the query field's keys to the tag-search controller" do
    tag_search = build_stubbed(:galleries_tag_search)
    search_path = gallery_tag_search_path(tag_search.gallery)
    component = described_class.new(tag_search:, search_path:)

    render_inline(component)

    field = page.find_field("Tag search query")
    expect(field["data-action"].split).to eq(
      %w[input->auto-submit-form#submit keydown->tag-search#navigate]
    )
    expect(field["data-tag-search-target"]).to eq("query")
  end

  it "submits to a gallery path when the caller supplies one" do
    tag_search = build_stubbed(:galleries_tag_search)
    search_path = gallery_tag_search_path(tag_search.gallery)
    component = described_class.new(tag_search:, search_path:)

    render_inline(component)

    expect(page).to have_css("form[action='#{search_path}'][method='get']")
  end

  it "renders extra search parameters under the search namespace" do
    tag_search = build_stubbed(:galleries_tag_search)
    search_path = gallery_tag_search_path(tag_search.gallery)
    component = described_class.new(
      tag_search:,
      search_path:,
      extra_search_params: {mode: "auto_add", auto_add_source_id: 12}
    )

    render_inline(component)

    expect(page).to have_css(
      "input[type='hidden'][name='tag_search[mode]'][value='auto_add']",
      visible: :all
    )
    expect(page).to have_css(
      "input[type='hidden'][name='tag_search[auto_add_source_id]'][value='12']",
      visible: :all
    )
  end

  it "renders no extra hidden fields when the caller passes none" do
    tag_search = build_stubbed(:galleries_tag_search)
    search_path = gallery_tag_search_path(tag_search.gallery)
    component = described_class.new(tag_search:, search_path:)

    render_inline(component)

    expect(page).not_to have_css("input[name='tag_search[mode]']")
    expect(page).not_to have_css(
      "input[name='tag_search[auto_add_source_id]']"
    )
  end
end

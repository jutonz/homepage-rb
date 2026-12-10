# typed: strict

module Galleries
  class ImageTagSearchComponent < ApplicationComponent
    erb_template <<~ERB
      <div data-controller="tag-search">
        <h3 class="text-lg mb-3">Add tag</h3>

        <%= render(Galleries::TagSearches::FormComponent.new(
          tag_search: @tag_search,
          search_path: gallery_image_tag_search_path(@gallery, @image)
        )) %>

        <div data-tag-search-target="results">
          <%= render(Galleries::TagSearches::ResultsComponent.new(
            tag_search: @tag_search
          )) %>
        </div>

        <%= turbo_frame_tag(
          "image-recent-tags",
          src: gallery_image_recent_tags_path(@gallery, @image),
          loading: :lazy,
          data: {controller: "refresh-on-visible"}
        ) %>
      </div>
    ERB

    sig { params(tag_search: Galleries::TagSearch).void }
    def initialize(tag_search:)
      @tag_search = tag_search
      @gallery = T.let(tag_search.gallery, Gallery)
      @image = T.let(tag_search.image, T.nilable(Galleries::Image))
    end
  end
end

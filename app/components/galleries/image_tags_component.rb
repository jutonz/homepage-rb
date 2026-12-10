# typed: strict

module Galleries
  class ImageTagsComponent < ApplicationComponent
    erb_template <<~ERB
      <%= turbo_frame_tag("image-tags") do %>
        <div class="flex mb-5 flex-wrap gap-2" data-role="tags">
          <span class="hidden only:block">
            This image doesn't have any tags yet.
          </span>
          <% @tags.each do |tag| %>
            <%= render(Galleries::RemovableTagPillComponent.new(
              tag:,
              frame_id: tag,
              remove_path:
                gallery_image_tag_path(@gallery, @image, tag),
              turbo_confirm:
                "Really remove tag '\#{tag.name}'?"
            )) %>
          <% end %>
        </div>
      <% end %>
    ERB

    sig { params(image: Galleries::Image).void }
    def initialize(image:)
      @image = image
      @gallery = T.let(T.must(image.gallery), Gallery)
      @tags = T.let(
        image.tags.includes(:gallery).order(:name),
        ActiveRecord::Relation
      )
    end
  end
end

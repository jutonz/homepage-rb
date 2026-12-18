# typed: strict

module Galleries
  class ImageThumbnailComponent < ApplicationComponent
    erb_template <<~ERB
      <%= link_to(
        gallery_image_path(@gallery, @image),
        class: link_classes,
        data: {
          role: "image-thumbnail",
          image_id: @image.id,
          turbo: false,
          gallery_select_target: "image",
          action: "click->gallery-select#toggleImage"
        }
      ) do %>
        <div class="flex justify-center">
          <% if @image.video? %>
            <div class="relative" data-role="video-thumbnail">
              <% if @image.poster_processed? %>
                <%= image_tag(@image.poster) %>
              <% else %>
                <div
                  data-role="video-poster-placeholder"
                  class="
                    size-50
                    bg-gray-700 <%# theme-lint:allow poster, not a surface %>
                  "
                ></div>
              <% end %>
              <span
                data-role="video-overlay"
                class="absolute inset-0 flex items-center
                       justify-center"
              >
                <span
                  class="flex items-center justify-center w-12 h-12
                         rounded-full bg-black/50"
                >
                  <svg
                    class="w-6 h-6 text-white"
                    viewBox="0 0 24 24"
                    fill="currentColor"
                    aria-hidden="true"
                  >
                    <path d="M8 5v14l11-7z" />
                  </svg>
                </span>
              </span>
            </div>
          <% elsif @image.file.variable? %>
            <%= image_tag(@image.file.variant(:thumb)) %>
          <% else %>
            <%= image_tag(@image.file) %>
          <% end %>
        </div>
      <% end %>
    ERB

    sig do
      params(
        image: Galleries::Image,
        select_mode: T::Boolean,
        selected_ids: T::Array[String]
      ).void
    end
    def initialize(image:, select_mode: false, selected_ids: [])
      @image = image
      @gallery = T.let(T.must(image.gallery), Gallery)
      @select_mode = select_mode
      @selected_ids = selected_ids
    end

    private

    sig { returns(T.nilable(String)) }
    def link_classes
      "gallery-image--selected" if @select_mode &&
        @selected_ids.include?(@image.id.to_s)
    end
  end
end

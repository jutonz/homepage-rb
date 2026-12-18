# typed: strict

module Plants
  class InboxImageComponent < ApplicationComponent
    erb_template <<~ERB
      <div
        class="p-2 bg-surface shadow-sm hover:shadow-md transition-shadow"
        data-image-id="<%= @inbox_image.id %>"
      >
        <div class="flex justify-center mb-2">
          <%= link_to(inbox_image_path(@inbox_image)) do %>
            <%= image_tag(@inbox_image.file, loading: "lazy") %>
          <% end %>
        </div>
        <div class="text-xs text-fg-tertiary mb-2">
          Taken <%= @inbox_image.taken_at.to_date %>
        </div>
        <% if action.present? %>
          <div class="mt-2">
            <%= action %>
          </div>
        <% end %>
      </div>
    ERB

    renders_one :action

    sig { params(inbox_image: Plants::InboxImage).void }
    def initialize(inbox_image:)
      @inbox_image = inbox_image
    end
  end
end

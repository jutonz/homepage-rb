# typed: strict

module Plants
  class PlantImageComponent < ApplicationComponent
    erb_template <<~ERB
      <div
        class="p-2 bg-surface shadow-sm hover:shadow-md transition-shadow"
        data-image-id="<%= @plant_image.id %>"
      >
        <div class="flex justify-center mb-2">
          <%= link_to(plant_plant_image_path(@plant, @plant_image)) do %>
            <%= image_tag(
              @plant_image.file.variant(:thumb),
              loading: "lazy"
            ) %>
          <% end %>
        </div>
        <% if @plant_image.taken_at.present? %>
          <div class="text-xs text-fg-tertiary mb-2">
            Taken <%= @plant_image.taken_at.to_date %>
          </div>
        <% end %>
        <% if action.present? %>
          <div class="mt-2">
            <%= action %>
          </div>
        <% end %>
      </div>
    ERB

    renders_one :action

    sig { params(plant_image: Plants::PlantImage).void }
    def initialize(plant_image:)
      @plant_image = plant_image
      @plant = T.let(plant_image.plant, T.nilable(Plants::Plant))
    end
  end
end

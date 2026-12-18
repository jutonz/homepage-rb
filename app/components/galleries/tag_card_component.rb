# typed: strict

module Galleries
  class TagCardComponent < ApplicationComponent
    CLASSIFICATION_CARD_CLASSES = T.let(
      {
        "none" =>
          "border-line hover:bg-surface-muted hover:border-line-strong",
        "subject" =>
          "bg-purple-50 border-purple-200 " \
          "hover:bg-purple-100 hover:border-purple-300 " \
          "dark:bg-purple-950 dark:border-purple-800 " \
          "dark:hover:bg-purple-900 dark:hover:border-purple-700",
        "system" =>
          "bg-red-50 border-red-200 " \
          "hover:bg-red-100 hover:border-red-300 " \
          "dark:bg-red-950 dark:border-red-800 " \
          "dark:hover:bg-red-900 dark:hover:border-red-700",
        "artist" =>
          "bg-teal-50 border-teal-200 " \
          "hover:bg-teal-100 hover:border-teal-300 " \
          "dark:bg-teal-950 dark:border-teal-800 " \
          "dark:hover:bg-teal-900 dark:hover:border-teal-700"
      }.freeze,
      T::Hash[String, String]
    )

    erb_template <<~ERB
      <%= link_to(
        gallery_tag_path(@tag.gallery, @tag),
        data: {role: "tag"},
        class: @card_classes
      ) do %>
        <div class="flex justify-between items-center">
          <div class="flex items-center gap-2">
            <span class="font-medium text-fg group-hover:text-fg-secondary"><%= @tag.name %></span>
            <%= render(
              Galleries::TagClassificationPillComponent.new(tag: @tag)
            ) %>
          </div>
          <span class="text-sm text-fg-muted bg-surface-strong px-2 py-1 rounded-full"><%= @tag.image_tags_count %></span>
        </div>
      <% end %>
    ERB

    sig { params(tag: Galleries::Tag).void }
    def initialize(tag:)
      @tag = tag
      @card_classes = T.let(
        card_classes_for(tag.classification),
        String
      )
    end

    private

    sig { params(classification: String).returns(String) }
    def card_classes_for(classification)
      base = "block p-4 border rounded-lg " \
        "transition-colors duration-200 group"
      variant = CLASSIFICATION_CARD_CLASSES.fetch(
        classification,
        CLASSIFICATION_CARD_CLASSES["none"]
      )
      "#{base} #{variant}"
    end
  end
end

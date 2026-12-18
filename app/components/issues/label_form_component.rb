# typed: strict

module Issues
  class LabelFormComponent < ApplicationComponent
    erb_template <<~ERB
      <%= helpers.simple_form_for(@label) do |form| %>
        <%= form.input(:name, autofocus: true) %>
        <%= form.input(
          :color,
          as: :radio_buttons,
          required: true,
          collection: color_options,
          label_method: :last,
          value_method: :first,
          collection_wrapper_tag: :div,
          collection_wrapper_class: "flex flex-col gap-2",
          wrapper_html: {
            role: "radiogroup",
            "aria-label": "Color"
          },
          item_label_class: "inline-flex items-center gap-2"
        ) %>
        <%= form.button(:submit, class: "mt-4") %>
      <% end %>
    ERB

    sig { params(label: Issues::Label).void }
    def initialize(label:)
      @label = label
    end

    private

    sig { returns(T::Array[[String, ActiveSupport::SafeBuffer]]) }
    def color_options
      Issues::Label.colors.keys.map do |key|
        color = T.cast(key, String)
        pill = PillComponent.new(text: option_text, color: color.to_sym)
        [color, helpers.safe_join([color.humanize, render(pill)], " ")]
      end
    end

    sig { returns(String) }
    def option_text
      @label.name.presence || "Label"
    end
  end
end

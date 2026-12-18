# typed: strict

module Issues
  class LabelPillComponent < ApplicationComponent
    erb_template <<~ERB
      <%= render(
        PillComponent.new(
          text: @label.name,
          color: @label.color.to_sym,
          size: @size,
          class_name: @class_name
        )
      ) %>
    ERB

    sig do
      params(
        label: Issues::Label,
        size: Symbol,
        class_name: T.nilable(String)
      ).void
    end
    def initialize(label:, size: :medium, class_name: nil)
      @label = label
      @size = size
      @class_name = class_name
    end
  end
end

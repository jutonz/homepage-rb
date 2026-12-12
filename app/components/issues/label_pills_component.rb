# typed: strict

module Issues
  class LabelPillsComponent < ApplicationComponent
    erb_template <<~ERB
      <ul aria-label="Labels" class="<%= list_classes %>">
        <% @labels.each do |label| %>
          <li class="max-w-full">
            <%= render(
              PillComponent.new(text: label.name, color: :gray, size: @size)
            ) %>
          </li>
        <% end %>
      </ul>
    ERB

    sig do
      params(labels: T::Enumerable[Issues::Label], size: Symbol).void
    end
    def initialize(labels:, size: :medium)
      @labels = labels
      @size = size
    end

    sig { returns(String) }
    def list_classes
      (@size == :small) ? "flex flex-wrap gap-1 mt-2" : "flex flex-wrap gap-2"
    end

    sig { returns(T::Boolean) }
    def render?
      @labels.any?
    end
  end
end

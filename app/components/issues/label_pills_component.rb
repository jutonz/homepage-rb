# typed: true

module Issues
  class LabelPillsComponent < ApplicationComponent
    erb_template <<~ERB
      <ul aria-label="Labels" class="mb-4 flex flex-wrap gap-2">
        <% @labels.each do |label| %>
          <li>
            <%= render(PillComponent.new(text: label.name, color: :gray)) %>
          </li>
        <% end %>
      </ul>
    ERB

    sig { params(labels: T::Enumerable[Issues::Label]).void }
    def initialize(labels:)
      @labels = labels
    end

    sig { returns(T::Boolean) }
    def render?
      @labels.any?
    end
  end
end

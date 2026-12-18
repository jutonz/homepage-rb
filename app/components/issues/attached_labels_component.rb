# typed: strict

module Issues
  class AttachedLabelsComponent < ApplicationComponent
    ID = "issue_labels"

    erb_template <<~ERB
      <div id="<%= ID %>" class="contents">
        <% if @labels.any? %>
          <%= render(Issues::LabelPillsComponent.new(labels: @labels)) %>
        <% else %>
          <p class="text-sm text-fg-muted">None</p>
        <% end %>
      </div>
    ERB

    sig { params(labels: T::Array[Issues::Label]).void }
    def initialize(labels:)
      @labels = labels
    end
  end
end

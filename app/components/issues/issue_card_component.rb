# typed: strict

module Issues
  class IssueCardComponent < ApplicationComponent
    erb_template <<~ERB
      <%# draggable="false" stops the browser from dragging the
          link itself, which hides the pointer moves from
          SortableJS in fallback mode %>
      <%= link_to(
        issue_path(@issue),
        id: self.class.target_id(@issue),
        draggable: "false",
        data: {
          role: "issue",
          issue_id: @issue.id,
          position_url: issue_position_path(@issue)
        },
        class: "
          block p-3 break-words border border-gray-200 rounded-lg
          bg-white font-medium text-gray-900 hover:border-gray-300
          focus:outline-none focus:ring-2 focus:ring-sky-500
          focus:ring-offset-2
        "
      ) do %>
        <span class="text-gray-500"><%= @issue.identifier %></span>
        <%= @issue.title %>
        <%= render(
          Issues::LabelPillsComponent.new(
            labels: @issue.labels, size: :small
          )
        ) %>
      <% end %>
    ERB

    sig { params(issue: Issue).returns(String) }
    def self.target_id(issue)
      ActionView::RecordIdentifier.dom_id(issue, :card)
    end

    sig { params(issue: Issue).void }
    def initialize(issue:)
      @issue = T.let(issue, Issue)
    end
  end
end

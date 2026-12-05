# typed: true

module Issues
  class IssueListComponent < ApplicationComponent
    FAILURE_MESSAGE = "Could not move the Issue."

    erb_template <<~ERB
      <div
        class="flex flex-col gap-2 mt-6"
        data-controller="issue-list"
        data-action="
          keydown@window->issue-list#move
          keydown@window->issue-list#reorder
        "
        data-issue-list-previous-id-value="<%= @neighbors.previous_id %>"
        data-issue-list-next-id-value="<%= @neighbors.next_id %>"
      >
        <% @issues.each do |issue| %>
          <%= link_to(
            issue_path(issue),
            data: {
              role: "issue",
              issue_list_target: "row",
              issue_id: issue.id,
              position_url: issue_position_path(issue)
            },
            class: "
              flex items-center justify-between gap-3 p-4 break-words border
              border-gray-200 rounded-lg font-medium text-gray-900
              hover:bg-gray-50 hover:border-gray-300
            "
          ) do %>
            <span class="min-w-0">
              <span class="text-gray-500"><%= issue.identifier %></span>
              <%= issue.title %>
            </span>

            <%= render(IssueStatusPillComponent.new(issue:)) %>
          <% end %>
        <% end %>

        <template data-issue-list-target="failure">
          <div
            class="
              flex flex-col gap-y-3 fixed bottom-20 left-4 right-4 md:left-10
              md:right-10
            "
          >
            <%= render(
              FlashComponent.new(message: FAILURE_MESSAGE, type: :alert)
            ) %>
          </div>
        </template>
      </div>
    ERB

    sig do
      params(
        issues: T::Enumerable[Issue],
        neighbors: Issues::PageNeighborsQuery::Neighbors
      ).void
    end
    def initialize(issues:, neighbors:)
      @issues = issues
      @neighbors = neighbors
    end
  end
end

# typed: true

module Issues
  class LinkRowComponent < ApplicationComponent
    erb_template <<~ERB
      <li
        id="<%= helpers.dom_id(@result.link) %>"
        class="flex items-center gap-2 py-1"
      >
        <%= link_to(
          helpers.issue_path(@result.other_issue),
          class: "min-w-0 break-words"
        ) do %>
          <span class="text-gray-500">
            <%= @result.other_issue.identifier %>
          </span>
          <%= @result.other_issue.title %>
        <% end %>
        <%= helpers.button_to(
          "Remove",
          helpers.issue_link_path(@issue, @result.link),
          method: :delete,
          class: "button button--small button--secondary",
          aria: {label: "Remove link to \#{@result.other_issue.identifier}"}
        ) %>
      </li>
    ERB

    def initialize(issue:, result:)
      @issue = issue
      @result = result
    end
  end
end

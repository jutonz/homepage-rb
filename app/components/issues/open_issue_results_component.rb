# typed: true

module Issues
  class OpenIssueResultsComponent < ApplicationComponent
    FRAME_ID = "open_issue_results"

    erb_template <<~ERB
      <%= helpers.turbo_frame_tag(FRAME_ID, target: "_top") do %>
        <% @issues.each do |issue| %>
          <%= helpers.link_to(
            helpers.issue_path(issue),
            data: {role: "palette-result"},
            class: "block px-3 py-2 rounded-sm data-active:bg-sky-100"
          ) do %>
            <span class="text-gray-500"><%= issue.identifier %></span>
            <%= issue.title %>
          <% end %>
        <% end %>
        <% if empty_result? %>
          <p class="px-3 py-2 text-gray-500">
            No Issues match "<%= @query %>"
          </p>
        <% end %>
      <% end %>
    ERB

    def initialize(issues:, query:)
      @issues = issues
      @query = query
    end

    private

    def empty_result?
      @query.present? && @issues.none?
    end
  end
end

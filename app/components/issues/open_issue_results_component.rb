# typed: strict

module Issues
  class OpenIssueResultsComponent < ApplicationComponent
    FRAME_ID = "open_issue_results"

    erb_template <<~ERB
      <%= helpers.turbo_frame_tag(FRAME_ID, target: "_top") do %>
        <% if recent? %>
          <% if @issues.any? %>
            <h4 class="px-3 pt-3 text-xs font-semibold text-gray-500">
              Recent
            </h4>
          <% end %>
          <% @issues.each do |issue| %>
            <%= helpers.link_to(
              helpers.issue_path(issue),
              data: {role: "palette-result"},
              class: "
                flex items-baseline justify-between gap-3 px-3 py-2
                rounded-sm data-active:bg-sky-100
              "
            ) do %>
              <span class="min-w-0 truncate">
                <span class="text-gray-500"><%= issue.identifier %></span>
                <%= issue.title %>
              </span>
              <span class="shrink-0 text-xs text-gray-500">
                <%= render(RelativeTimeComponent.new(time: issue.updated_at)) %>
              </span>
            <% end %>
          <% end %>
        <% else %>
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
        <% end %>
        <% if empty_result? %>
          <p class="px-3 py-2 text-gray-500">
            No Issues match "<%= @query %>"
          </p>
        <% end %>
      <% end %>
    ERB

    sig do
      params(
        issues: T::Enumerable[Issue],
        query: T.nilable(String)
      ).void
    end
    def initialize(issues:, query:)
      @issues = T.let(issues, T::Enumerable[Issue])
      @query = T.let(query, T.nilable(String))
    end

    private

    sig { returns(T::Boolean) }
    def recent?
      @query.to_s.strip.empty?
    end

    sig { returns(T::Boolean) }
    def empty_result?
      @query.present? && @issues.none?
    end
  end
end

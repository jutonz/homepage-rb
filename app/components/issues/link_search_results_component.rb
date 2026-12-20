# typed: strict

module Issues
  class LinkSearchResultsComponent < ApplicationComponent
    FRAME_ID = "issue_link_search_results"

    erb_template <<~ERB
      <%= helpers.turbo_frame_tag(FRAME_ID) do %>
        <% @issues.each do |other| %>
          <%= helpers.button_to(
            helpers.issue_links_path(@issue),
            params: {link: {type: @type, issue_id: other.id}},
            data: {role: "palette-result"},
            class: "
              flex w-full items-center gap-2 px-3 py-2 text-left rounded-sm
              data-active:bg-sky-100 dark:data-active:bg-sky-950
            "
          ) do %>
            <span class="min-w-0 break-words">
              <span class="text-fg-muted"><%= other.identifier %></span>
              <%= other.title %>
            </span>
            <span class="ml-auto shrink-0 whitespace-nowrap">
              <%= render(IssueStatusPillComponent.new(issue: other)) %>
            </span>
          <% end %>
        <% end %>
        <% if empty_result? %>
          <p class="px-3 py-2 text-fg-muted">
            No Issues match "<%= @query %>"
          </p>
        <% end %>
      <% end %>
    ERB

    sig do
      params(
        issue: Issue,
        issues: T::Array[Issue],
        type: String,
        query: String
      ).void
    end
    def initialize(issue:, issues:, type:, query:)
      @issue = T.let(issue, Issue)
      @issues = T.let(issues, T::Array[Issue])
      @type = T.let(type, String)
      @query = T.let(query, String)
    end

    private

    sig { returns(T::Boolean) }
    def empty_result?
      @query.present? && @issues.none?
    end
  end
end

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
            class: "block w-full px-3 py-2 text-left"
          ) do %>
            <span class="text-gray-500"><%= other.identifier %></span>
            <%= other.title %>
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

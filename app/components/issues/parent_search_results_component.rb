# typed: strict

module Issues
  class ParentSearchResultsComponent < ApplicationComponent
    FRAME_ID = "issue_parent_search_results"

    erb_template <<~ERB
      <%= helpers.turbo_frame_tag(FRAME_ID) do %>
        <% @issues.each do |other| %>
          <%= helpers.button_to(
            helpers.issue_parent_path(@issue),
            method: :patch,
            params: {parent_id: other.id},
            data: {role: "palette-result"},
            class: "
              block w-full px-3 py-2 text-left rounded-sm
              data-active:bg-sky-100
            "
          ) do %>
            <span class="text-gray-500"><%= other.identifier %></span>
            <%= other.title %>
            <span
              class="ml-2 text-sm text-blue-600 whitespace-nowrap"
            >Set as parent</span>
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
        query: String
      ).void
    end
    def initialize(issue:, issues:, query:)
      @issue = T.let(issue, Issue)
      @issues = T.let(issues, T::Array[Issue])
      @query = T.let(query, String)
    end

    private

    sig { returns(T::Boolean) }
    def empty_result?
      @query.present? && @issues.none?
    end
  end
end

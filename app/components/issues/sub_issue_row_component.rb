# typed: strict

module Issues
  class SubIssueRowComponent < ApplicationComponent
    erb_template <<~ERB
      <li
        id="<%= self.class.target_id(@issue) %>"
        class="flex items-center gap-2 py-1"
      >
        <%= link_to(
          @issue.identifier,
          helpers.issue_path(@issue),
          class: "shrink-0 text-blue-600 dark:text-blue-400 " \
            "hover:text-blue-800 dark:hover:text-blue-300"
        ) %>
        <span class="min-w-0"><%= @issue.title %></span>
        <span class="shrink-0 whitespace-nowrap">
          <%= render(IssueStatusPillComponent.new(issue: @issue)) %>
        </span>
      </li>
    ERB

    sig { params(issue: Issue).returns(String) }
    def self.target_id(issue)
      ActionView::RecordIdentifier.dom_id(issue, :sub_issue_row)
    end

    sig { params(issue: Issue).void }
    def initialize(issue:)
      @issue = T.let(issue, Issue)
    end
  end
end

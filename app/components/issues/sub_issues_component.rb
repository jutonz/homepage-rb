# typed: strict

module Issues
  class SubIssuesComponent < ApplicationComponent
    erb_template <<~ERB
      <section class="mt-6">
        <h2 class="text-lg font-semibold">Sub-issues</h2>
        <ul>
          <% @sub_issues.each do |sub_issue| %>
            <li class="flex items-center gap-2 py-1">
              <%= link_to(
                sub_issue.identifier,
                helpers.issue_path(sub_issue),
                class: "shrink-0 text-blue-600 hover:text-blue-800"
              ) %>
              <span class="min-w-0"><%= sub_issue.title %></span>
              <span class="shrink-0 whitespace-nowrap">
                <%= render(IssueStatusPillComponent.new(issue: sub_issue)) %>
              </span>
            </li>
          <% end %>
        </ul>
      </section>
    ERB

    sig { params(issue: Issue).void }
    def initialize(issue:)
      @sub_issues = T.let(
        issue.sub_issues.includes(:project).order(:number).to_a,
        T::Array[Issue]
      )
    end

    sig { returns(T::Boolean) }
    def render?
      @sub_issues.any?
    end
  end
end

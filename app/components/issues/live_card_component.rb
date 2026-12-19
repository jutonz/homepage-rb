# typed: strict

module Issues
  class LiveCardComponent < ApplicationComponent
    erb_template <<~ERB
      <%= render(
        Issues::IssueCardComponent.new(
          issue: @issue, blockers: @blockers, sub_issues: @sub_issues
        )
      ) %>
      <%= render(
        Issues::BlockersPanelComponent.new(issue: @issue, blockers: @blockers)
      ) %>
      <%= render(
        Issues::SubIssuesPanelComponent.new(
          issue: @issue, sub_issues: @sub_issues
        )
      ) %>
    ERB

    sig do
      params(
        issue: Issue,
        blockers: T::Array[Issue],
        sub_issues: T::Array[Issue]
      ).void
    end
    def initialize(issue:, blockers:, sub_issues:)
      @issue = issue
      @blockers = blockers
      @sub_issues = sub_issues
    end
  end
end

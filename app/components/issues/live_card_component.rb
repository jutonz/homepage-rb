# typed: strict

module Issues
  class LiveCardComponent < ApplicationComponent
    erb_template <<~ERB
      <%= render(
        Issues::IssueCardComponent.new(issue: @issue, blockers: @blockers)
      ) %>
      <%= render(
        Issues::BlockersPanelComponent.new(issue: @issue, blockers: @blockers)
      ) %>
    ERB

    sig { params(issue: Issue, blockers: T::Array[Issue]).void }
    def initialize(issue:, blockers:)
      @issue = issue
      @blockers = blockers
    end
  end
end

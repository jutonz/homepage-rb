# typed: strict

module Issues
  class SubIssueProgressComponent < ApplicationComponent
    RADIUS = 6
    CIRCUMFERENCE = T.let((2 * Math::PI * RADIUS).round(3), Numeric)

    erb_template <<~ERB
      <span
        data-role="sub-issue-progress"
        data-action="
          mouseenter->card-panel#show
          mouseleave->card-panel#hideSoon
          click->card-panel#pin
        "
        data-card-panel-id-param="<%= panel_id %>"
        class="inline-flex mr-1 align-[-0.12em] cursor-pointer"
      >
        <svg
          viewBox="0 0 16 16"
          aria-hidden="true"
          class="size-4 shrink-0 -rotate-90"
        >
          <circle
            cx="8" cy="8" r="<%= RADIUS %>" fill="none" stroke-width="2.5"
            class="stroke-track"
          />
          <% if closed_count.positive? %>
            <circle
              cx="8" cy="8" r="<%= RADIUS %>" fill="none" stroke-width="2.5"
              stroke-dasharray="<%= arc_length %> <%= CIRCUMFERENCE %>"
              data-role="sub-issue-progress-arc"
              class="stroke-green-600 dark:stroke-green-400"
            />
          <% end %>
        </svg>
      </span>
    ERB

    sig { params(issue: Issue, sub_issues: T::Array[Issue]).void }
    def initialize(issue:, sub_issues:)
      @issue = issue
      @sub_issues = sub_issues
    end

    sig { returns(T::Boolean) }
    def render?
      @sub_issues.any?
    end

    private

    sig { returns(Integer) }
    def closed_count
      @sub_issues.count(&:closed?)
    end

    sig { returns(Numeric) }
    def arc_length
      (CIRCUMFERENCE * closed_count / @sub_issues.size).round(3)
    end

    sig { returns(String) }
    def panel_id
      Issues::SubIssuesPanelComponent.panel_id(@issue)
    end
  end
end

# typed: strict

module Issues
  class SubIssuesPanelComponent < ApplicationComponent
    erb_template <<~ERB
      <div
        popover="auto"
        id="<%= panel_id %>"
        role="group"
        aria-labelledby="<%= panel_id %>_heading"
        data-role="sub-issues-panel"
        data-card-panel-target="panel"
        data-ctrl-navigation
        data-card-panel-issue-id="<%= @issue.id %>"
        data-action="
          mouseenter->card-panel#keep
          mouseleave->card-panel#hideSoon
          keydown->card-panel#navigate
          focusout->card-panel#leave
        "
        class="
          m-0 w-72 max-w-[calc(100vw-1rem)] max-h-72 overflow-y-auto
          rounded-lg border border-line bg-surface p-0 text-sm shadow-lg
          [position-area:bottom_span-right]
          [position-try-fallbacks:flip-block,flip-inline,flip-block_flip-inline]
        "
      >
        <p
          id="<%= panel_id %>_heading"
          class="
            flex justify-between gap-2 px-3 pt-2 pb-1 text-xs font-semibold
            text-fg-muted
          "
        >
          <span><%= @issue.identifier %> Sub-issues</span>
          <span class="font-normal tabular-nums"><%= progress_label %></span>
        </p>
        <ul class="pb-1">
          <% sorted.each do |sub_issue| %>
            <li>
              <%= link_to(
                issue_path(sub_issue),
                class: "
                  flex items-center gap-2 px-3 py-1.5 text-fg-secondary
                  hover:bg-surface-strong focus:bg-surface-strong
                  focus:outline-none
                "
              ) do %>
                <%= render(
                  IssueStatusIconComponent.new(status: sub_issue.status)
                ) %>
                <span class="text-fg-muted"><%= sub_issue.identifier %></span>
                <span class="<%= title_class(sub_issue) %>"><%=
                  sub_issue.title
                %></span>
              <% end %>
            </li>
          <% end %>
        </ul>
      </div>
    ERB

    sig { params(issue: Issue).returns(String) }
    def self.panel_id(issue)
      ActionView::RecordIdentifier.dom_id(issue, :sub_issues_panel)
    end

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

    sig { returns(String) }
    def panel_id
      self.class.panel_id(@issue)
    end

    sig { returns(String) }
    def progress_label
      "#{@sub_issues.count(&:closed?)} of #{@sub_issues.size} closed"
    end

    sig { returns(T::Array[Issue]) }
    def sorted
      @sub_issues.sort_by(&:number)
    end

    sig { params(sub_issue: Issue).returns(String) }
    def title_class(sub_issue)
      return "min-w-0 break-words" unless sub_issue.closed?

      "min-w-0 break-words text-fg-muted line-through"
    end
  end
end

# typed: strict

module Issues
  class BoardComponent < ApplicationComponent
    FAILURE_MESSAGE = "Could not move the Issue."

    erb_template <<~ERB
      <div
        id="<%= self.class.target_id(@project) %>"
        class="
          flex flex-col flex-1 min-h-100 mt-6 -mb-4 pb-4 overflow-x-auto
        "
        data-controller="issue-board card-panel"
        data-issue-board-failure-message-value="<%= FAILURE_MESSAGE %>"
        data-action="
          keydown@window->issue-board#navigate
          keydown@window->card-panel#key
          mouseover->card-panel#track
          mouseout->card-panel#untrack
          issue-board:drag-start->card-panel#closeAll
        "
      >
        <div class="flex flex-1 min-h-0 gap-4 w-max">
          <% columns.each do |status, label, issues| %>
            <section
              class="flex flex-col w-72 shrink-0 rounded-lg bg-well"
              aria-label="<%= label %>"
              data-role="board-column"
            >
              <div class="flex items-center gap-2 px-4 pt-3">
                <%= heading(status, label) %>
                <%= new_issue_link(status, label) %>
              </div>
              <div
                class="
                  flex flex-col flex-1 min-h-0 overflow-y-auto scroll-py-2
                "
              >
                <div
                  class="
                    flex flex-col flex-none min-h-full gap-2 px-2 pt-1 pb-4
                  "
                  id="<%= self.class.column_id(@project, status) %>"
                  data-issue-board-target="column"
                  data-status="<%= status %>"
                ><% issues.each do |issue| %><%= render(
                  Issues::IssueCardComponent.new(
                    issue:, blockers: blockers_of(issue),
                    sub_issues: sub_issues_of(issue)
                  )
                ) %><% end %></div>
                <% if (cursor = @cursors[status]) %>
                  <%= render(
                    Issues::BoardColumnLoaderComponent.new(
                      project: @project, status:, cursor:
                    )
                  ) %>
                <% end %>
              </div>
            </section>
          <% end %>
        </div>

        <% @issues.each do |issue| %>
          <%= render(
            Issues::BlockersPanelComponent.new(
              issue:, blockers: blockers_of(issue)
            )
          ) %>
          <%= render(
            Issues::SubIssuesPanelComponent.new(
              issue:, sub_issues: sub_issues_of(issue)
            )
          ) %>
        <% end %>
      </div>
    ERB

    sig { params(project: Issues::Project).returns(String) }
    def self.target_id(project)
      ActionView::RecordIdentifier.dom_id(project, :board)
    end

    sig do
      params(project: Issues::Project, status: T.any(String, Symbol))
        .returns(String)
    end
    def self.column_id(project, status)
      ActionView::RecordIdentifier.dom_id(project, "#{status}_column")
    end

    sig do
      params(
        project: Issues::Project,
        issues: T::Enumerable[Issue],
        blockers: T::Hash[Integer, T::Array[Issue]],
        sub_issues: T::Hash[Integer, T::Array[Issue]],
        cursors: T::Hash[String, Integer]
      ).void
    end
    def initialize(project:, issues:, blockers: {}, sub_issues: {}, cursors: {})
      @project = T.let(project, Issues::Project)
      @issues = T.let(issues, T::Enumerable[Issue])
      @blockers = T.let(blockers, T::Hash[Integer, T::Array[Issue]])
      @sub_issues = T.let(sub_issues, T::Hash[Integer, T::Array[Issue]])
      @cursors = T.let(cursors, T::Hash[String, Integer])
    end

    private

    sig { params(issue: Issue).returns(T::Array[Issue]) }
    def sub_issues_of(issue)
      @sub_issues.fetch(issue.id, [])
    end

    sig { params(issue: Issue).returns(T::Array[Issue]) }
    def blockers_of(issue)
      @blockers.fetch(issue.id, [])
    end

    sig do
      params(status: String, label: String)
        .returns(ActiveSupport::SafeBuffer)
    end
    def heading(status, label)
      tag.h2(
        safe_join([render(IssueStatusIconComponent.new(status:)), label]),
        class: "flex min-w-0 items-center gap-2 font-semibold"
      )
    end

    sig do
      params(status: String, label: String)
        .returns(ActiveSupport::SafeBuffer)
    end
    def new_issue_link(status, label)
      name = "New Issue in #{label}"
      link_to(
        new_project_issue_path(@project, issue: {status:}),
        aria: {label: name},
        title: name,
        class: "
          ml-auto shrink-0 rounded p-0.5 text-fg-muted hover:text-fg
          focus:outline-none focus-visible:ring-2 focus-visible:ring-sky-500
          focus-visible:ring-offset-2
        "
      ) do
        tag.svg(
          tag.path(d: "M8 3v10M3 8h10"),
          viewBox: "0 0 16 16",
          fill: "none",
          stroke: "currentColor",
          "stroke-width": "1.5",
          "stroke-linecap": "round",
          "aria-hidden": "true",
          class: "size-4"
        )
      end
    end

    sig { returns(T::Array[[String, String, T::Array[Issue]]]) }
    def columns
      by_status = @issues.group_by(&:status)
      Issue.statuses.map do |status, label|
        key = status.to_s
        [key, label, by_status.fetch(key, [])]
      end
    end
  end
end

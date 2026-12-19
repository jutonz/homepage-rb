# typed: strict

module Issues
  class IssueCardComponent < ApplicationComponent
    erb_template <<~ERB
      <%# draggable="false" stops the browser from dragging the
          link itself, which hides the pointer moves from
          SortableJS in fallback mode %>
      <%= link_to(
        issue_path(@issue),
        id: self.class.target_id(@issue),
        draggable: "false",
        data: {
          role: "issue",
          issue_id: @issue.id,
          issue_identifier: @issue.identifier,
          branch_name: @issue.branch_name,
          position_url: issue_position_path(@issue)
        },
        class: "
          block p-3 break-words border border-line rounded-lg
          bg-surface font-medium text-fg hover:border-line-strong
          focus:outline-none focus:ring-2 focus:ring-sky-500
          focus:ring-offset-2
        "
      ) do %>
        <%= render(
          Issues::BlockedIndicatorComponent.new(
            issue: @issue, blockers: @blockers
          )
        ) %>
        <%= render(
          Issues::SubIssueProgressComponent.new(
            issue: @issue, sub_issues: @sub_issues
          )
        ) %>
        <span class="text-fg-muted"><%= @issue.identifier %></span>
        <%= @issue.title %><%= blocked_text %><%= sub_issues_text %>
        <%= render(
          Issues::LabelPillsComponent.new(
            labels: @issue.labels, size: :small
          )
        ) %>
      <% end %>
    ERB

    sig { params(issue: Issue).returns(String) }
    def self.target_id(issue)
      ActionView::RecordIdentifier.dom_id(issue, :card)
    end

    sig do
      params(
        issue: Issue,
        blockers: T::Array[Issue],
        sub_issues: T::Array[Issue]
      ).void
    end
    def initialize(issue:, blockers: [], sub_issues: [])
      @issue = T.let(issue, Issue)
      @blockers = T.let(blockers, T::Array[Issue])
      @sub_issues = T.let(sub_issues, T::Array[Issue])
    end

    private

    sig { returns(T.nilable(ActiveSupport::SafeBuffer)) }
    def blocked_text
      count = @blockers.size
      return if count.zero?

      tag.span(
        ", blocked by #{count} open #{"Issue".pluralize(count)}",
        data: {role: "blocked-text"},
        class: "[clip-path:inset(50%)] text-[0px]"
      )
    end

    sig { returns(T.nilable(ActiveSupport::SafeBuffer)) }
    def sub_issues_text
      total = @sub_issues.size
      return if total.zero?

      tag.span(
        ", #{@sub_issues.count(&:closed?)} of #{total} Sub-issues closed",
        data: {role: "sub-issues-text"},
        class: "[clip-path:inset(50%)] text-[0px]"
      )
    end
  end
end

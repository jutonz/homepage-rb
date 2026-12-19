# typed: strict

module Issues
  class SubIssuesComponent < ApplicationComponent
    erb_template <<~ERB
      <section id="<%= self.class.target_id(@issue) %>" class="mt-6">
        <div class="flex flex-wrap items-baseline justify-between gap-x-4">
          <h2 class="text-lg font-semibold">Sub-issues</h2>
          <span class="shrink-0 text-sm text-fg-muted" data-sub-issue-progress>
            <%= progress_label %>
          </span>
        </div>
        <div
          class="mt-2 mb-1 flex h-1.5 overflow-hidden rounded-full bg-track"
          aria-hidden="true"
          data-sub-issue-progress-bar
        >
          <span
            class="bg-green-600"
            style="width: <%= percent_of_total(done_count) %>%"
          ></span>
          <span
            class="bg-red-500"
            style="width: <%= percent_of_total(cancelled_count) %>%"
          ></span>
        </div>
        <ul>
          <% @sub_issues.each do |sub_issue| %>
            <%= render(Issues::SubIssueRowComponent.new(issue: sub_issue)) %>
          <% end %>
        </ul>
      </section>
    ERB

    sig { params(issue: Issue).returns(String) }
    def self.target_id(issue)
      ActionView::RecordIdentifier.dom_id(issue, :sub_issues)
    end

    sig { params(issue: Issue).returns(String) }
    def self.container_id(issue)
      ActionView::RecordIdentifier.dom_id(issue, :sub_issues_container)
    end

    sig { params(issue: Issue).void }
    def initialize(issue:)
      @issue = T.let(issue, Issue)
      @sub_issues = T.let(
        issue.sub_issues.includes(:project).order(:number).to_a,
        T::Array[Issue]
      )
    end

    sig { returns(T::Boolean) }
    def render?
      @sub_issues.any?
    end

    private

    sig { returns(String) }
    def progress_label
      "#{done_count + cancelled_count} of #{@sub_issues.size} closed"
    end

    sig { returns(Integer) }
    def done_count
      @sub_issues.count { it.status == "done" }
    end

    sig { returns(Integer) }
    def cancelled_count
      @sub_issues.count { it.status == "cancelled" }
    end

    sig { params(count: Integer).returns(Numeric) }
    def percent_of_total(count)
      (100.0 * count / @sub_issues.size).round(2)
    end
  end
end

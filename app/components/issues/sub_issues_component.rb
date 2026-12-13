# typed: strict

module Issues
  class SubIssuesComponent < ApplicationComponent
    erb_template <<~ERB
      <section class="mt-6">
        <div class="flex flex-wrap items-baseline justify-between gap-x-4">
          <h2 class="text-lg font-semibold">Sub-issues</h2>
          <span class="shrink-0 text-sm text-gray-500" data-sub-issue-progress>
            <%= progress_label %>
          </span>
        </div>
        <div
          class="mt-2 mb-1 flex h-1.5 overflow-hidden rounded-full bg-gray-200"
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

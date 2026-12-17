# typed: strict

module Issues
  class BoardComponent < ApplicationComponent
    FAILURE_MESSAGE = "Could not move the Issue."

    erb_template <<~ERB
      <div
        class="
          flex flex-col flex-1 min-h-100 mt-6 -mb-4 pb-4 overflow-x-auto
        "
        data-controller="issue-board"
        data-action="keydown@window->issue-board#navigate"
      >
        <div class="flex flex-1 min-h-0 gap-4 w-max">
          <% columns.each do |status, label, issues| %>
            <section
              class="flex flex-col w-72 shrink-0 rounded-lg bg-gray-50"
              aria-label="<%= label %>"
              data-role="board-column"
            >
              <%= heading(status, label) %>
              <div
                class="
                  flex flex-col flex-1 min-h-0 gap-2 px-2 pt-1 pb-4
                  overflow-y-auto scroll-py-2
                "
                data-issue-board-target="column"
                data-status="<%= status %>"
              >
                <% issues.each do |issue| %>
                  <%# draggable="false" stops the browser from dragging the
                      link itself, which hides the pointer moves from
                      SortableJS in fallback mode %>
                  <%= link_to(
                    issue_path(issue),
                    draggable: "false",
                    data: {
                      role: "issue",
                      issue_id: issue.id,
                      position_url: issue_position_path(issue)
                    },
                    class: "
                      block p-3 break-words border border-gray-200 rounded-lg
                      bg-white font-medium text-gray-900 hover:border-gray-300
                      focus:outline-none focus:ring-2 focus:ring-sky-500
                      focus:ring-offset-2
                    "
                  ) do %>
                    <span class="text-gray-500"><%= issue.identifier %></span>
                    <%= issue.title %>
                    <%= render(
                      Issues::LabelPillsComponent.new(
                        labels: issue.labels, size: :small
                      )
                    ) %>
                  <% end %>
                <% end %>
              </div>
            </section>
          <% end %>
        </div>

        <template data-issue-board-target="failure">
          <div
            class="
              flex flex-col gap-y-3 fixed bottom-20 left-4 right-4 md:left-10
              md:right-10
            "
          >
            <%= render(
              FlashComponent.new(message: FAILURE_MESSAGE, type: :alert)
            ) %>
          </div>
        </template>
      </div>
    ERB

    sig { params(issues: T::Enumerable[Issue]).void }
    def initialize(issues:)
      @issues = T.let(issues, T::Enumerable[Issue])
    end

    private

    sig do
      params(status: String, label: String)
        .returns(ActiveSupport::SafeBuffer)
    end
    def heading(status, label)
      tag.h2(
        safe_join([render(IssueStatusIconComponent.new(status:)), label]),
        class: "flex items-center gap-2 px-4 pt-3 font-semibold"
      )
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

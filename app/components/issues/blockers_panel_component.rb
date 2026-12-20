# typed: strict

module Issues
  class BlockersPanelComponent < ApplicationComponent
    erb_template <<~ERB
      <div
        popover="auto"
        id="<%= panel_id %>"
        role="group"
        aria-labelledby="<%= panel_id %>_heading"
        data-role="blockers-panel"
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
          class="px-3 pt-2 pb-1 text-xs font-semibold text-fg-muted"
        ><%= @issue.identifier %> is blocked by</p>
        <ul class="pb-1">
          <% @blockers.each do |blocker| %>
            <li>
              <%= link_to(
                issue_path(blocker),
                class: "
                  flex items-center gap-2 px-3 py-1.5 text-fg-secondary
                  hover:bg-surface-strong focus:bg-surface-strong
                  focus:outline-none
                "
              ) do %>
                <%= render(
                  IssueStatusIconComponent.new(status: blocker.status)
                ) %>
                <span class="text-fg-muted"><%= blocker.identifier %></span>
                <span class="min-w-0 break-words"><%= blocker.title %></span>
              <% end %>
            </li>
          <% end %>
        </ul>
      </div>
    ERB

    sig { params(issue: Issue).returns(String) }
    def self.panel_id(issue)
      ActionView::RecordIdentifier.dom_id(issue, :blockers)
    end

    sig { params(issue: Issue, blockers: T::Array[Issue]).void }
    def initialize(issue:, blockers:)
      @issue = issue
      @blockers = blockers
    end

    sig { returns(T::Boolean) }
    def render?
      @blockers.any?
    end

    private

    sig { returns(String) }
    def panel_id
      self.class.panel_id(@issue)
    end
  end
end

# typed: strict

module Issues
  class StatusMenuComponent < ApplicationComponent
    ROW_CLASS = T.let(
      "
        flex w-full cursor-pointer items-center gap-2 px-3 py-1.5 text-left
        text-sm text-fg-secondary hover:bg-surface-strong
        focus:bg-surface-strong focus:outline-none
      ".squish,
      String
    )

    KEY_CLASS = T.let(
      "w-4 text-center font-sans text-xs text-fg-subtle",
      String
    )

    erb_template <<~ERB
      <button
        type="button"
        id="<%= self.class.trigger_id(@issue) %>"
        popovertarget="<%= menu_id %>"
        aria-label="Change status"
        class="
          inline-flex cursor-pointer rounded-full hover:brightness-95
          focus:outline-none focus-visible:ring-2 focus-visible:ring-sky-500
          focus-visible:ring-offset-2
        "
      >
        <%= render(IssueStatusPillComponent.new(issue: @issue)) %>
      </button>
      <div
        id="<%= menu_id %>"
        popover
        data-controller="status-menu"
        data-ctrl-navigation
        data-action="
          beforetoggle->status-menu#reset
          keydown->status-menu#navigate
          submit->status-menu#close
        "
        class="
          m-0 mt-1 w-60 max-w-[calc(100vw-2rem)] rounded-lg border
          border-line bg-surface text-sm shadow-lg
          [position-area:bottom_span-right]
          [position-try-fallbacks:flip-inline]
        "
      >
        <%# type="search" makes the first Escape clear the text in Chromium %>
        <input
          type="text"
          autofocus
          autocomplete="off"
          placeholder="Change status…"
          aria-label="Filter statuses"
          data-status-menu-target="filter"
          data-action="input->status-menu#filter"
          class="
            block w-full border-0 border-b border-line px-3 py-2 text-sm
            focus:ring-0
          "
        >
        <div class="py-1">
          <% Issue.statuses.each_with_index do |(key, label), index| %>
            <% if key == @issue.status %>
              <button
                type="button"
                popovertarget="<%= menu_id %>"
                popovertargetaction="hide"
                aria-current="true"
                data-status-menu-target="option"
                data-label="<%= label %>"
                class="<%= ROW_CLASS %>"
              >
                <%= row(key, label, index, current: true) %>
              </button>
            <% else %>
              <%= helpers.button_to(
                helpers.issue_status_path(@issue),
                method: :patch,
                params: {status: key},
                class: ROW_CLASS,
                data: {status_menu_target: "option", label:}
              ) do %>
                <%= row(key, label, index, current: false) %>
              <% end %>
            <% end %>
          <% end %>
        </div>
      </div>
    ERB

    sig { params(issue: Issue).returns(String) }
    def self.trigger_id(issue)
      "#{ActionView::RecordIdentifier.dom_id(issue)}_status_trigger"
    end

    sig { params(issue: Issue).returns(String) }
    def self.menu_id(issue)
      "#{ActionView::RecordIdentifier.dom_id(issue)}_status_menu"
    end

    sig { params(issue: Issue).void }
    def initialize(issue:)
      @issue = issue
    end

    private

    sig { returns(String) }
    def menu_id = self.class.menu_id(@issue)

    sig do
      params(
        key: String,
        label: String,
        index: Integer,
        current: T::Boolean
      ).returns(ActiveSupport::SafeBuffer)
    end
    def row(key, label, index, current:)
      safe_join([
        render(IssueStatusIconComponent.new(status: key)),
        tag.span(label, class: "flex-1"),
        (check if current),
        tag.kbd(index + 1, class: KEY_CLASS)
      ].compact)
    end

    sig { returns(ActiveSupport::SafeBuffer) }
    def check
      tag.svg(
        viewBox: "0 0 20 20",
        fill: "currentColor",
        class: "size-4 text-sky-600 dark:text-sky-400",
        aria: {hidden: true},
        data: {role: "current-status"}
      ) do
        tag.path(
          fill_rule: "evenodd",
          clip_rule: "evenodd",
          d: "M16.7 5.3a1 1 0 0 1 0 1.4l-8 8a1 1 0 0 1-1.4 0l-4-4a1 1 " \
            "0 1 1 1.4-1.4L8 12.6l7.3-7.3a1 1 0 0 1 1.4 0Z"
        )
      end
    end
  end
end

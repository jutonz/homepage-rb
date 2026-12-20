# typed: strict

module Issues
  class LabelMenuComponent < ApplicationComponent
    ROW_CLASS = T.let(
      "
        flex w-full cursor-pointer items-center gap-2 px-3 py-1.5 text-left
        text-sm text-fg-secondary hover:bg-surface-strong
        has-focus:bg-surface-strong
      ".squish,
      String
    )

    erb_template <<~ERB
      <button
        type="button"
        id="<%= self.class.trigger_id(@issue) %>"
        popovertarget="<%= menu_id %>"
        aria-label="Change labels"
        title="Change labels"
        class="
          inline-flex size-5 cursor-pointer items-center justify-center
          rounded text-fg-subtle hover:bg-surface-strong
          hover:text-fg-secondary focus:outline-none focus-visible:ring-2
          focus-visible:ring-sky-500
        "
      >
        <svg xmlns="http://www.w3.org/2000/svg" fill="none"
          viewBox="0 0 24 24" stroke-width="1.5" stroke="currentColor"
          class="size-3.5" aria-hidden="true">
          <path stroke-linecap="round" stroke-linejoin="round"
            d="m16.862 4.487 1.687-1.688a1.875 1.875 0 1 1 2.652 2.652
              L10.582 16.07a4.5 4.5 0 0 1-1.897 1.13L6 18l.8-2.685a4.5 4.5 0 0
              1 1.13-1.897l8.932-8.931Zm0 0L19.5 7.125" />
        </svg>
      </button>
      <div
        id="<%= menu_id %>"
        popover
        data-controller="label-menu"
        data-ctrl-navigation
        data-action="
          beforetoggle->label-menu#reset
          keydown->label-menu#navigate
          change->label-menu#submit
        "
        class="
          m-0 mt-1 w-60 max-w-[calc(100vw-2rem)] rounded-lg border
          border-line bg-surface text-sm shadow-lg
          [position-area:bottom_span-right]
          [position-try:flip-inline,flip-block,flip-block_flip-inline,top]
        "
      >
        <input
          type="text"
          autofocus
          autocomplete="off"
          placeholder="Change labels…"
          aria-label="Filter labels"
          data-label-menu-target="filter"
          data-action="input->label-menu#filter"
          class="
            block w-full border-0 border-b border-line px-3 py-2 text-sm
            focus:ring-0
          "
        >
        <form
          action="<%= helpers.issue_label_set_path(@issue) %>"
          method="post"
          data-label-menu-target="form"
          class="max-h-72 overflow-y-auto py-1"
        >
          <input type="hidden" name="_method" value="patch">
          <input
            type="hidden"
            name="authenticity_token"
            value="<%= helpers.form_authenticity_token %>"
          >
          <input type="hidden" name="label_ids[]" value="">
          <% @labels.each do |label| %>
            <label
              class="<%= ROW_CLASS %>"
              data-label-menu-target="option"
              data-label="<%= label.name %>"
            >
              <input
                type="checkbox"
                name="label_ids[]"
                value="<%= label.id %>"
                <%= "checked" if @attached_ids.include?(label.id) %>
                class="size-4 rounded border-line-strong text-sky-600"
              >
              <span class="min-w-0 flex-1 truncate"><%= label.name %></span>
            </label>
          <% end %>
          <% if @labels.empty? %>
            <p class="px-3 py-1.5 text-fg-muted">
              No Labels yet.
              <%= link_to("Create a Label", helpers.new_label_path,
                class: "text-blue-600 dark:text-blue-400 " \
                  "hover:text-blue-800 dark:hover:text-blue-300") %>
            </p>
          <% end %>
          <p
            hidden
            data-label-menu-target="empty"
            class="px-3 py-1.5 text-fg-muted"
          >No Labels match.</p>
        </form>
      </div>
    ERB

    sig do
      params(issue: Issue, attached: T::Array[Issues::Label]).void
    end
    def initialize(issue:, attached:)
      @issue = issue
      @attached_ids = T.let(attached.map(&:id), T::Array[T.nilable(Integer)])
      @labels = T.let(
        Issues::Label.where(user_id: issue.user_id).in_name_order.to_a,
        T::Array[Issues::Label]
      )
    end

    sig { params(issue: Issue).returns(String) }
    def self.trigger_id(issue)
      "#{ActionView::RecordIdentifier.dom_id(issue)}_label_trigger"
    end

    private

    sig { returns(String) }
    def menu_id
      "#{ActionView::RecordIdentifier.dom_id(@issue)}_label_menu"
    end
  end
end

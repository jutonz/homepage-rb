# typed: strict

module Issues
  class LabelMenuComponent < ApplicationComponent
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
        <%= render(
          Issues::LabelMenuFormComponent.new(
            issue: @issue, attached: @attached
          )
        ) %>
      </div>
    ERB

    sig do
      params(issue: Issue, attached: T::Array[Issues::Label]).void
    end
    def initialize(issue:, attached:)
      @issue = issue
      @attached = T.let(attached, T::Array[Issues::Label])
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

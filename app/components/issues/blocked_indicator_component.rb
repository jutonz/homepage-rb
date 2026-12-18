# typed: strict

module Issues
  class BlockedIndicatorComponent < ApplicationComponent
    erb_template <<~ERB
      <span
        data-role="blocked-indicator"
        data-action="
          mouseenter->blockers-panel#show
          mouseleave->blockers-panel#hideSoon
          click->blockers-panel#pin
        "
        data-blockers-panel-id-param="<%= panel_id %>"
        class="
          inline-flex mr-1 align-[-0.12em] text-amber-600
          dark:text-amber-400 cursor-pointer
        "
      >
        <svg
          viewBox="0 0 16 16"
          fill="none"
          stroke="currentColor"
          stroke-width="1.5"
          stroke-linejoin="round"
          aria-hidden="true"
          class="size-4 shrink-0 text-amber-600 dark:text-amber-400"
        >
          <path d="M5.5 1.75h5l3.75 3.75v5l-3.75 3.75h-5L1.75 10.5v-5Z"/>
          <path d="M5 8h6" stroke-linecap="round"/>
        </svg>
      </span>
    ERB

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
      Issues::BlockersPanelComponent.panel_id(@issue)
    end
  end
end

# typed: strict

class CopyButtonComponent < ApplicationComponent
  RESET_DELAY_MS = 2000

  erb_template <<~ERB
    <span
      class="inline-flex"
      data-controller="copy"
      data-copy-value-value="<%= @value %>"
      data-copy-delay-value="<%= RESET_DELAY_MS %>"
      data-copy-label-value="<%= @label %>"
    >
      <button
        type="button"
        aria-label="<%= @label %>"
        title="<%= @label %>"
        class="
          cursor-pointer rounded p-1 text-fg-muted hover:text-fg-secondary
        "
        data-copy-target="button"
        data-action="copy#copy"
      >
        <svg data-copy-target="idleIcon" xmlns="http://www.w3.org/2000/svg"
          fill="none" viewBox="0 0 24 24" stroke-width="1.5"
          stroke="currentColor" class="size-4" aria-hidden="true">
          <path stroke-linecap="round" stroke-linejoin="round"
            d="M15.666 3.888A2.25 2.25 0 0 0 13.5 2.25h-3
              c-1.03 0-1.9.693-2.166 1.638m7.332 0
              c.055.194.084.4.084.612v0a.75.75 0 0 1-.75.75H9
              a.75.75 0 0 1-.75-.75v0c0-.212.03-.418.084-.612
              m7.332 0
              c.646.049 1.288.11 1.927.184 1.1.128 1.907 1.077 1.907 2.185
              V19.5a2.25 2.25 0 0 1-2.25 2.25H6.75
              A2.25 2.25 0 0 1 4.5 19.5V6.257
              c0-1.108.806-2.057 1.907-2.185
              a48.208 48.208 0 0 1 1.927-.184" />
        </svg>
        <svg data-copy-target="successIcon" hidden
          xmlns="http://www.w3.org/2000/svg" fill="none" viewBox="0 0 24 24"
          stroke-width="1.5" stroke="currentColor"
          class="size-4 text-green-600 dark:text-green-400" aria-hidden="true">
          <path stroke-linecap="round" stroke-linejoin="round"
            d="m4.5 12.75 6 6 9-13.5" />
        </svg>
        <svg data-copy-target="failureIcon" hidden
          xmlns="http://www.w3.org/2000/svg" fill="none" viewBox="0 0 24 24"
          stroke-width="1.5" stroke="currentColor"
          class="size-4 text-red-600 dark:text-red-400" aria-hidden="true">
          <path stroke-linecap="round" stroke-linejoin="round"
            d="M12 9v3.75m9-.75a9 9 0 1 1-18 0 9 9 0 0 1 18 0Z
              m-9 3.75h.008v.008H12v-.008Z" />
        </svg>
      </button>
      <span aria-live="polite" class="sr-only" data-copy-target="status"></span>
    </span>
  ERB

  sig { params(value: String, label: String).void }
  def initialize(value:, label:)
    @value = value
    @label = label
  end
end

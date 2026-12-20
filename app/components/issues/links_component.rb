# typed: strict

module Issues
  class LinksComponent < ApplicationComponent
    ID = "issue_links"

    erb_template <<~ERB
      <section
        id="<%= ID %>"
        class="mt-6 rounded-lg border border-line bg-surface"
      >
        <div
          class="
            flex flex-wrap items-center justify-between gap-x-4 gap-y-2
            border-b border-line px-4 py-2
          "
        >
          <h2 class="text-lg font-semibold">Links</h2>
          <button
            type="button"
            commandfor="<%= Issues::KeyboardShortcutsComponent::PALETTE_ID %>"
            command="--add-link"
            class="button button--small"
          >Add link</button>
        </div>
        <%= render(Issues::LinkRowsComponent.new(issue: @issue)) %>
      </section>
    ERB

    sig { params(issue: Issue).void }
    def initialize(issue:)
      @issue = T.let(issue, Issue)
    end
  end
end

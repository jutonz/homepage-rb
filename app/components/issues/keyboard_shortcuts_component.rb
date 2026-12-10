# typed: true

module Issues
  class KeyboardShortcutsComponent < ApplicationComponent
    SHORTCUTS = [
      ["⌘K or Ctrl K", "Open the command palette"],
      ["C", "Create an Issue"],
      ["S", "Change status"],
      ["G then I", "Go to Issues"],
      ["G then P", "Go to Projects"],
      ["O then I", "Open an Issue"]
    ].freeze

    NAVIGATION_SHORTCUTS = {
      :board => [
        ["J", "Focus the next Issue"],
        ["K", "Focus the previous Issue"],
        ["H", "Focus the Issue in the previous column"],
        ["L", "Focus the Issue in the next column"],
        ["Enter", "Open the focused Issue"]
      ],
      :projects => [
        ["J", "Focus the next Project"],
        ["K", "Focus the previous Project"],
        ["Enter", "Open the focused Project"]
      ],
      nil => []
    }.freeze

    HELP_SHORTCUT = ["?", "Show keyboard shortcuts"].freeze

    erb_template <<~ERB
      <div
        data-controller="keyboard-shortcuts"
        data-keyboard-shortcuts-new-issue-url-value="<%= new_issue_url %>"
        data-keyboard-shortcuts-issues-url-value="<%= issues_url %>"
        data-keyboard-shortcuts-projects-url-value="<%= projects_url %>"
        data-keyboard-shortcuts-status-menu-trigger-id-value=
          "<%= @status_menu_trigger_id %>"
        data-action="keydown@window->keyboard-shortcuts#handle:capture"
      >
        <dialog
          id="<%= PALETTE_ID %>"
          data-keyboard-shortcuts-target="palette"
          data-controller="command-palette"
          data-command-palette-url-value="<%= helpers.palette_search_path %>"
          data-command-palette-parent-url-value="<%= parent_search_url %>"
          data-action="
            close->command-palette#reset
            command->command-palette#command
            turbo:submit-end->command-palette#dismiss
            turbo:frame-load->command-palette#frameLoaded
          "
          aria-label="Command palette"
          class="
            mx-auto mt-24 w-[calc(100%-2rem)] max-w-lg rounded-lg p-0
            backdrop:bg-black/50
          "
        >
          <%# type="search" makes the first Escape clear the text in Chromium %>
          <div class="flex items-center border-b border-gray-200">
            <% if @issue %>
              <span
                hidden
                data-command-palette-target="chip"
                class="
                  ml-3 shrink-0 whitespace-nowrap rounded-sm bg-sky-100
                  px-2 py-0.5 text-sm
                "
              ><%= parent_action_label %></span>
            <% end %>
            <input
              type="text"
              autofocus
              autocomplete="off"
              aria-label="Search Issues and Projects"
              placeholder="Search Issues and Projects…"
              data-command-palette-target="query"
              data-action="
                input->command-palette#search
                keydown->command-palette#navigate
              "
              class="w-full border-0 p-3"
            >
          </div>
          <div
            data-command-palette-target="results"
            class="max-h-96 overflow-y-auto p-1"
          >
            <div data-role="palette-actions">
              <% actions.each do |label, url, keys| %>
                <%= link_to(
                  url,
                  data: {role: "palette-result", palette_action: label},
                  class: "
                    flex justify-between px-3 py-2 rounded-sm
                    data-active:bg-sky-100
                  "
                ) do %>
                  <span><%= label %></span>
                  <kbd class="text-xs text-gray-500"><%= keys %></kbd>
                <% end %>
              <% end %>
              <% if @issue %>
                <button
                  type="button"
                  commandfor="<%= PALETTE_ID %>"
                  command="--add-parent"
                  data-role="palette-result"
                  data-palette-action="<%= parent_action_label %>"
                  class="
                    flex w-full justify-between px-3 py-2 rounded-sm
                    data-active:bg-sky-100
                  "
                ><span><%= parent_action_label %></span></button>
              <% end %>
            </div>
            <%# target="_top" makes a result link leave the frame %>
            <%= helpers.turbo_frame_tag(
              Issues::PaletteResultsComponent::FRAME_ID,
              target: "_top"
            ) %>
          </div>
          <% if @issue %>
            <div
              hidden
              data-command-palette-target="parentResults"
              class="max-h-96 overflow-y-auto p-1"
            >
              <p
                data-command-palette-target="parentHint"
                class="px-3 py-2 text-gray-500"
              >Type to search Issues</p>
              <%= helpers.turbo_frame_tag(
                Issues::ParentSearchResultsComponent::FRAME_ID,
                target: "_top"
              ) %>
            </div>
          <% end %>
        </dialog>

        <dialog
          data-keyboard-shortcuts-target="openIssue"
          data-controller="command-palette"
          data-command-palette-url-value="<%= helpers.open_issue_search_path %>"
          data-action="
            close->command-palette#reset
            turbo:frame-load->command-palette#frameLoaded
          "
          aria-label="Open an Issue"
          class="
            mx-auto mt-24 w-[calc(100%-2rem)] max-w-lg rounded-lg p-0
            backdrop:bg-black/50
          "
        >
          <input
            type="text"
            autofocus
            autocomplete="off"
            aria-label="Search Issues"
            placeholder="Search Issues…"
            data-command-palette-target="query"
            data-action="
              input->command-palette#search
              keydown->command-palette#navigate
            "
            class="w-full border-0 border-b border-gray-200 p-3"
          >
          <div class="max-h-96 overflow-y-auto p-1">
            <%= helpers.turbo_frame_tag(
              Issues::OpenIssueResultsComponent::FRAME_ID,
              target: "_top"
            ) %>
          </div>
        </dialog>

        <dialog
          data-keyboard-shortcuts-target="help"
          aria-label="Keyboard shortcuts"
          class="
            mx-auto mt-24 w-[calc(100%-2rem)] max-w-md rounded-lg p-4
            backdrop:bg-black/50
          "
        >
          <h3 class="text-lg font-semibold mb-3">Keyboard shortcuts</h3>
          <dl
            class="grid grid-cols-[auto_1fr] gap-x-4 gap-y-2"
            data-role="shortcut-list"
          >
            <% shortcuts.each do |keys, label| %>
              <dt><kbd><%= keys %></kbd></dt>
              <dd><%= label %></dd>
            <% end %>
          </dl>
          <form method="dialog">
            <button class="button mt-4">Close</button>
          </form>
        </dialog>
      </div>
    ERB

    PALETTE_ID = "command_palette"

    def initialize(
      project:, status_menu_trigger_id: nil, navigation: nil, issue: nil
    )
      @issue = issue
      @project = project if project&.persisted?
      @navigation_shortcuts = NAVIGATION_SHORTCUTS.fetch(navigation)
      @status_menu_trigger_id = status_menu_trigger_id
    end

    private

    def new_issue_url
      helpers.new_project_issue_path(@project) if @project
    end

    def issues_url
      @project ? helpers.project_path(@project) : helpers.projects_path
    end

    def parent_search_url
      helpers.issue_parent_search_path(@issue) if @issue
    end

    def parent_action_label
      @issue.parent_id ? "Change parent" : "Add parent"
    end

    def projects_url
      helpers.projects_path
    end

    def shortcuts
      general = SHORTCUTS.reject do |(keys)|
        (keys == "C" && !@project) || (keys == "S" && !@status_menu_trigger_id)
      end
      general + @navigation_shortcuts + [HELP_SHORTCUT]
    end

    def actions
      [
        (["Create Issue", new_issue_url, "C"] if @project),
        ["Go to Issues", issues_url, "G I"],
        ["Go to Projects", projects_url, "G P"],
        ["Create Project", helpers.new_project_path, ""]
      ].compact
    end
  end
end

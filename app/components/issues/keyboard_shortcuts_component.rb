# typed: strict

module Issues
  class KeyboardShortcutsComponent < ApplicationComponent
    Shortcut = T.type_alias { [String, String] }

    class Action < T::Struct
      const :label, String
      const :keys, String
      const :url, T.nilable(String)
      const :command, T.nilable(String)
    end

    SHORTCUTS = T.let(
      [
        ["⌘K or Ctrl K", "Open the command palette"],
        ["C", "Create an Issue"],
        ["S", "Change status"],
        ["L", "Change labels"],
        ["⌘. or Ctrl .", "Copy Issue identifier"],
        ["⌘⇧. or Ctrl Shift .", "Copy Branch name"],
        ["G then I", "Go to Issues"],
        ["G then P", "Go to Projects"],
        ["O then I", "Open an Issue"],
        ["O then P", "Open a Project"],
        ["Ctrl N or Ctrl J", "Move down in a menu"],
        ["Ctrl P or Ctrl K", "Move up in a menu"]
      ].freeze,
      T::Array[Shortcut]
    )

    NAVIGATION_SHORTCUTS = T.let(
      {
        :board => [
          ["J", "Focus the next Issue"],
          ["K", "Focus the previous Issue"],
          ["H", "Focus the Issue in the previous column"],
          ["L", "Focus the Issue in the next column"],
          ["Enter", "Open the focused Issue"],
          ["B", "Show the Issues that block this Issue"],
          ["U", "Show the Sub-issues of this Issue"]
        ],
        :projects => [
          ["J", "Focus the next Project"],
          ["K", "Focus the previous Project"],
          ["Enter", "Open the focused Project"]
        ],
        :issue => [],
        nil => []
      }.freeze,
      T::Hash[T.nilable(Symbol), T::Array[Shortcut]]
    )

    BOARD_COPY_LABELS = T.let(
      {
        "⌘. or Ctrl ." => [
          "⌘. or Ctrl .", "Copy the focused Issue's identifier"
        ],
        "⌘⇧. or Ctrl Shift ." => [
          "⌘⇧. or Ctrl Shift .", "Copy the focused Issue's Branch name"
        ]
      }.freeze,
      T::Hash[String, Shortcut]
    )

    HELP_SHORTCUT = T.let(
      ["?", "Show keyboard shortcuts"].freeze,
      Shortcut
    )

    erb_template <<~ERB
      <div
        data-controller="keyboard-shortcuts"
        data-keyboard-shortcuts-new-issue-url-value="<%= new_issue_url %>"
        data-keyboard-shortcuts-issues-url-value="<%= issues_url %>"
        data-keyboard-shortcuts-projects-url-value="<%= projects_url %>"
        data-keyboard-shortcuts-status-menu-trigger-id-value=
          "<%= @status_menu_trigger_id %>"
        data-keyboard-shortcuts-label-menu-trigger-id-value=
          "<%= @label_menu_trigger_id %>"
        data-keyboard-shortcuts-issue-identifier-value=
          "<%= @issue&.identifier %>"
        data-keyboard-shortcuts-branch-name-value="<%= @issue&.branch_name %>"
        data-action="
          keydown@window->keyboard-shortcuts#handle:capture
          turbo:before-cache@document->keyboard-shortcuts#closeDialogs
        "
      >
        <%# Turbo clones the page right after turbo:before-cache, so the close
            event fires too late for the clone. Keep this reset binding. %>
        <dialog
          id="<%= PALETTE_ID %>"
          data-keyboard-shortcuts-target="palette"
          data-controller="command-palette"
          data-command-palette-url-value="<%= helpers.palette_search_path %>"
          data-command-palette-parent-url-value="<%= parent_search_url %>"
          data-command-palette-link-url-value="<%= link_search_url %>"
          data-action="
            close->command-palette#reset
            turbo:before-cache@document->command-palette#reset
            command->command-palette#command
            command->keyboard-shortcuts#command
            turbo:submit-end->command-palette#dismiss
            turbo:frame-load->command-palette#frameLoaded
            turbo:before-frame-render->command-palette#dropStaleRender
          "
          aria-label="Command palette"
          class="
            mx-auto mt-24 w-[calc(100%-2rem)] max-w-lg rounded-lg p-0
            bg-surface text-fg backdrop:bg-black/50
          "
        >
          <%# type="search" makes the first Escape clear the text in Chromium %>
          <div class="flex items-center border-b border-line">
            <% if @issue %>
              <span
                hidden
                data-command-palette-target="chip"
                class="
                  ml-3 shrink-0 whitespace-nowrap rounded-sm bg-sky-100
                  dark:bg-sky-950
                  px-2 py-0.5 text-sm
                "
              ><%= parent_action_label %></span>
              <label
                hidden
                data-command-palette-target="linkChip"
                class="
                  ml-3 inline-flex shrink-0 items-center rounded-sm
                  bg-sky-100 dark:bg-sky-950 text-sm
                "
              >
                <span class="pl-2">Link:</span>
                <select
                  aria-label="Link type"
                  data-command-palette-target="linkType"
                  data-action="change->command-palette#changeLinkType"
                  class="
                    border-0 bg-transparent py-0.5 pl-1 pr-7 text-sm
                    font-medium
                  "
                >
                  <% Issues::Link::READINGS.each do |type, label| %>
                    <option value="<%= type %>"><%= label %></option>
                  <% end %>
                </select>
              </label>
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
              <% actions.each do |action| %>
                <% if action.command %>
                  <button
                    type="button"
                    commandfor="<%= PALETTE_ID %>"
                    command="<%= action.command %>"
                    data-role="palette-result"
                    data-palette-action="<%= action.label %>"
                    class="
                      flex w-full justify-between px-3 py-2 rounded-sm
                      data-active:bg-sky-100 dark:data-active:bg-sky-950
                    "
                  >
                    <span><%= action.label %></span>
                    <kbd class="text-xs text-fg-muted"><%= action.keys %></kbd>
                  </button>
                <% else %>
                  <%= link_to(
                    action.url,
                    data: {
                      role: "palette-result", palette_action: action.label
                    },
                    class: "
                      flex justify-between px-3 py-2 rounded-sm
                      data-active:bg-sky-100 dark:data-active:bg-sky-950
                    "
                  ) do %>
                    <span><%= action.label %></span>
                    <kbd class="text-xs text-fg-muted"><%= action.keys %></kbd>
                  <% end %>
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
                    data-active:bg-sky-100 dark:data-active:bg-sky-950
                  "
                ><span><%= parent_action_label %></span></button>
                <button
                  type="button"
                  commandfor="<%= PALETTE_ID %>"
                  command="--add-link"
                  data-role="palette-result"
                  data-palette-action="Add link"
                  class="
                    flex w-full justify-between px-3 py-2 rounded-sm
                    data-active:bg-sky-100 dark:data-active:bg-sky-950
                  "
                ><span>Add link</span></button>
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
                class="px-3 py-2 text-fg-muted"
              >Type to search Issues</p>
              <%= helpers.turbo_frame_tag(
                Issues::ParentSearchResultsComponent::FRAME_ID,
                target: "_top"
              ) %>
            </div>
            <div
              hidden
              data-command-palette-target="linkResults"
              class="max-h-96 overflow-y-auto p-1"
            >
              <p
                data-command-palette-target="linkHint"
                class="px-3 py-2 text-fg-muted"
              >Type to search Issues</p>
              <%= helpers.turbo_frame_tag(
                Issues::LinkSearchResultsComponent::FRAME_ID,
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
            turbo:before-cache@document->command-palette#reset
            turbo:frame-load->command-palette#frameLoaded
            turbo:before-frame-render->command-palette#dropStaleRender
            keyboard-shortcuts:open-issue->command-palette#load
          "
          aria-label="Open an Issue"
          class="
            mx-auto mt-24 w-[calc(100%-2rem)] max-w-lg rounded-lg p-0
            bg-surface text-fg backdrop:bg-black/50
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
            class="w-full border-0 border-b border-line p-3"
          >
          <div class="max-h-96 overflow-y-auto p-1">
            <%= helpers.turbo_frame_tag(
              Issues::OpenIssueResultsComponent::FRAME_ID,
              target: "_top"
            ) %>
          </div>
        </dialog>

        <dialog
          data-keyboard-shortcuts-target="openProject"
          data-controller="command-palette"
          data-command-palette-url-value=
            "<%= helpers.open_project_search_path %>"
          data-action="
            close->command-palette#reset
            turbo:frame-load->command-palette#frameLoaded
            turbo:before-frame-render->command-palette#dropStaleRender
            turbo:before-cache@document->command-palette#reset
            keyboard-shortcuts:open-project->command-palette#load
          "
          aria-label="Open a Project"
          class="
            mx-auto mt-24 w-[calc(100%-2rem)] max-w-lg rounded-lg p-0
            bg-surface text-fg backdrop:bg-black/50
          "
        >
          <input
            type="text"
            autofocus
            autocomplete="off"
            aria-label="Search Projects"
            placeholder="Search Projects…"
            data-command-palette-target="query"
            data-action="
              input->command-palette#search
              keydown->command-palette#navigate
            "
            class="w-full border-0 border-b border-line p-3"
          >
          <div class="max-h-96 overflow-y-auto p-1">
            <%= helpers.turbo_frame_tag(
              Issues::OpenProjectResultsComponent::FRAME_ID,
              target: "_top"
            ) %>
          </div>
        </dialog>

        <dialog
          data-keyboard-shortcuts-target="help"
          aria-label="Keyboard shortcuts"
          class="
            mx-auto mt-24 w-[calc(100%-2rem)] max-w-md rounded-lg p-4
            bg-surface text-fg backdrop:bg-black/50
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

    sig do
      params(
        project: T.nilable(Issues::Project),
        status_menu_trigger_id: T.nilable(String),
        label_menu_trigger_id: T.nilable(String),
        navigation: T.nilable(Symbol),
        issue: T.nilable(Issue),
        board: T::Boolean
      ).void
    end
    def initialize(
      project:, status_menu_trigger_id: nil, label_menu_trigger_id: nil,
      navigation: nil, issue: nil, board: false
    )
      @issue = issue
      @board = board
      @project = T.let(
        (project if project&.persisted?),
        T.nilable(Issues::Project)
      )
      @navigation_shortcuts = T.let(
        NAVIGATION_SHORTCUTS.fetch(navigation),
        T::Array[Shortcut]
      )
      @status_menu_trigger_id = status_menu_trigger_id
      @label_menu_trigger_id = label_menu_trigger_id
    end

    private

    sig { returns(T.nilable(String)) }
    def new_issue_url
      helpers.new_project_issue_path(@project) if @project
    end

    sig { returns(String) }
    def issues_url
      @project ? helpers.project_path(@project) : helpers.projects_path
    end

    sig { returns(T.nilable(String)) }
    def parent_search_url
      helpers.issue_parent_search_path(@issue) if @issue
    end

    sig { returns(T.nilable(String)) }
    def link_search_url
      helpers.issue_link_search_path(@issue) if @issue
    end

    sig { returns(String) }
    def parent_action_label
      parent_id = T.must(@issue).parent_id
      parent_id ? "Change parent" : "Add parent"
    end

    sig { returns(String) }
    def projects_url
      helpers.projects_path
    end

    sig { returns(T::Array[Shortcut]) }
    def shortcuts
      general = SHORTCUTS.reject do |(keys)|
        (keys == "C" && !@project) ||
          (keys == "S" && !@status_menu_trigger_id) ||
          (keys == "L" && !@label_menu_trigger_id) ||
          (keys.include?(".") && !@issue && !@board)
      end
      general = general.map { |row| board_copy_row(row) } unless @issue
      general + @navigation_shortcuts + [HELP_SHORTCUT]
    end

    sig { params(row: Shortcut).returns(Shortcut) }
    def board_copy_row(row)
      keys, _label = row
      BOARD_COPY_LABELS.fetch(keys) { row }
    end

    sig { returns(T::Array[Action]) }
    def actions
      [
        (
          if @project
            Action.new(label: "Create Issue", keys: "C", url: new_issue_url)
          end
        ),
        Action.new(label: "Go to Issues", keys: "G I", url: issues_url),
        Action.new(label: "Go to Projects", keys: "G P", url: projects_url),
        Action.new(
          label: "Open an Issue", keys: "O I", command: "--open-issue"
        ),
        Action.new(
          label: "Open a Project", keys: "O P", command: "--open-project"
        ),
        Action.new(
          label: "Create Project", keys: "", url: helpers.new_project_path
        )
      ].compact
    end
  end
end

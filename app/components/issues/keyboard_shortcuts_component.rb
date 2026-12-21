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

    class Group < T::Struct
      const :heading, T.nilable(String)
      const :shortcuts, T::Array[Shortcut]
    end

    GLOBAL_SHORTCUTS = T.let(
      [
        ["⌘K or Ctrl K", "Open the command palette"],
        ["G then I", "Go to Issues"],
        ["G then P", "Go to Projects"],
        ["O then I", "Open an Issue"],
        ["O then P", "Open a Project"],
        ["?", "Show keyboard shortcuts"]
      ].freeze,
      T::Array[Shortcut]
    )

    CREATE_SHORTCUT = T.let(["C", "Create an Issue"].freeze, Shortcut)
    STATUS_SHORTCUT = T.let(["S", "Change status"].freeze, Shortcut)
    LABELS_SHORTCUT = T.let(["L", "Change labels"].freeze, Shortcut)

    COPY_SHORTCUTS = T.let(
      [
        ["⌘. or Ctrl .", "Copy the Issue identifier"],
        ["⌘⇧. or Ctrl Shift .", "Copy the Branch name"]
      ].freeze,
      T::Array[Shortcut]
    )

    MENU_SHORTCUTS = T.let(
      [
        ["Ctrl N or Ctrl J", "Move down in a menu"],
        ["Ctrl P or Ctrl K", "Move up in a menu"]
      ].freeze,
      T::Array[Shortcut]
    )

    BOARD_GROUPS = T.let(
      [
        Group.new(
          heading: "Move focus",
          shortcuts: [
            ["H", "Focus the Issue in the previous column"],
            ["J", "Focus the next Issue"],
            ["K", "Focus the previous Issue"],
            ["L", "Focus the Issue in the next column"]
          ]
        ),
        Group.new(
          heading: "With an Issue focused",
          shortcuts: [
            ["Enter", "Open the Issue"],
            ["B", "List blockers"],
            ["U", "List Sub-issues"],
            *COPY_SHORTCUTS
          ]
        )
      ].freeze,
      T::Array[Group]
    )

    NAVIGATION_GROUPS = T.let(
      {
        :projects => [
          Group.new(
            heading: "Move focus",
            shortcuts: [
              ["J", "Focus the next Project"],
              ["K", "Focus the previous Project"]
            ]
          ),
          Group.new(
            heading: "With a Project focused",
            shortcuts: [["Enter", "Open the Project"]]
          )
        ],
        :issue => [],
        nil => []
      }.freeze,
      T::Hash[T.nilable(Symbol), T::Array[Group]]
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
            mx-auto mt-24 max-h-[calc(100dvh-7rem)] w-[calc(100%-2rem)]
            overflow-y-auto rounded-lg p-4 bg-surface text-fg
            backdrop:bg-black/50
            <%= @page_groups.any? ? "max-w-3xl" : "max-w-md" %>
          "
        >
          <div
            class="
              grid gap-4
              <% if @page_groups.any? %>
                md:grid-cols-[14rem_1fr] md:grid-rows-[auto_1fr]
              <% end %>
            "
          >
            <h3
              tabindex="-1"
              autofocus
              class="text-lg font-semibold focus:outline-none"
            >Keyboard shortcuts</h3>
            <% if @page_groups.any? %>
              <section
                data-role="page-shortcuts"
                aria-labelledby="page_shortcuts_heading"
                class="
                  md:col-start-2 md:row-span-2 md:row-start-1
                  md:border-l md:border-line md:pl-4
                "
              >
                <h4
                  id="page_shortcuts_heading"
                  class="text-sm font-semibold"
                >On this page</h4>
                <% @page_groups.each do |group| %>
                  <div data-role="shortcut-group" class="mt-3">
                    <% if group.heading %>
                      <h5 class="text-xs font-medium text-fg-muted">
                        <%= group.heading %>
                      </h5>
                    <% end %>
                    <dl data-role="shortcut-list">
                      <% group.shortcuts.each do |keys, label| %>
                        <div
                          class="
                            flex justify-between gap-4 border-b border-line
                            py-1.5 last:border-b-0
                          "
                        >
                          <dt><%= label %></dt>
                          <dd class="whitespace-nowrap">
                            <kbd><%= keys %></kbd>
                          </dd>
                        </div>
                      <% end %>
                    </dl>
                  </div>
                <% end %>
              </section>
            <% end %>
            <section
              data-role="global-shortcuts"
              aria-labelledby="global_shortcuts_heading"
              class="text-fg-muted"
            >
              <h4
                id="global_shortcuts_heading"
                class="text-sm font-semibold"
              >Global shortcuts</h4>
              <dl data-role="shortcut-list" class="mt-3 space-y-2">
                <% GLOBAL_SHORTCUTS.each do |keys, label| %>
                  <div>
                    <dt><%= label %></dt>
                    <dd class="whitespace-nowrap"><kbd><%= keys %></kbd></dd>
                  </div>
                <% end %>
              </dl>
            </section>
          </div>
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
      @navigation_groups = T.let(
        NAVIGATION_GROUPS.fetch(navigation),
        T::Array[Group]
      )
      @status_menu_trigger_id = status_menu_trigger_id
      @label_menu_trigger_id = label_menu_trigger_id
      @page_groups = T.let(build_page_groups, T::Array[Group])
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

    sig { returns(T::Array[Group]) }
    def build_page_groups
      groups = [Group.new(heading: nil, shortcuts: page_shortcuts)]
      groups.concat(BOARD_GROUPS) if @board
      groups.concat(@navigation_groups)
      groups.reject { it.shortcuts.empty? }
    end

    sig { returns(T::Array[Shortcut]) }
    def page_shortcuts
      [
        (CREATE_SHORTCUT if @project),
        (STATUS_SHORTCUT if @status_menu_trigger_id),
        (LABELS_SHORTCUT if @label_menu_trigger_id),
        *(COPY_SHORTCUTS if @issue && !@board),
        *(MENU_SHORTCUTS if @issue || @board)
      ].compact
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

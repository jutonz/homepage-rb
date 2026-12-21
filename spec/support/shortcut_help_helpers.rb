module ShortcutHelpHelpers
  GLOBAL_ROWS = [
    ["Open the command palette", "⌘K or Ctrl K"],
    ["Go to Issues", "G then I"],
    ["Go to Projects", "G then P"],
    ["Open an Issue", "O then I"],
    ["Open a Project", "O then P"],
    ["Show keyboard shortcuts", "?"]
  ].freeze

  COPY_ROWS = [
    ["Copy the Issue identifier", "⌘. or Ctrl ."],
    ["Copy the Branch name", "⌘⇧. or Ctrl Shift ."]
  ].freeze

  MENU_ROWS = [
    ["Move down in a menu", "Ctrl N or Ctrl J"],
    ["Move up in a menu", "Ctrl P or Ctrl K"]
  ].freeze

  BOARD_GROUPS = [
    [
      "Move focus",
      [
        ["Focus the Issue in the previous column", "H"],
        ["Focus the next Issue", "J"],
        ["Focus the previous Issue", "K"],
        ["Focus the Issue in the next column", "L"]
      ]
    ],
    [
      "With an Issue focused",
      [
        ["Open the Issue", "Enter"],
        ["List blockers", "B"],
        ["List Sub-issues", "U"],
        *COPY_ROWS
      ]
    ]
  ].freeze

  PROJECT_GROUPS = [
    [
      "Move focus",
      [["Focus the next Project", "J"], ["Focus the previous Project", "K"]]
    ],
    ["With a Project focused", [["Open the Project", "Enter"]]]
  ].freeze

  def global_help_rows = GLOBAL_ROWS

  def copy_help_rows = COPY_ROWS

  def menu_help_rows = MENU_ROWS

  def board_help_groups = BOARD_GROUPS

  def project_help_groups = PROJECT_GROUPS

  def board_page_groups
    [[nil, [["Create an Issue", "C"], *MENU_ROWS]], *BOARD_GROUPS]
  end

  def issue_page_groups
    [
      [
        nil,
        [
          ["Create an Issue", "C"], ["Change status", "S"],
          ["Change labels", "L"], *COPY_ROWS, *MENU_ROWS
        ]
      ]
    ]
  end

  def issue_page_groups_without_project
    [[nil, [["Change status", "S"], *COPY_ROWS, *MENU_ROWS]]]
  end

  def only_create_groups
    [[nil, [["Create an Issue", "C"]]]]
  end

  def help_dialog
    page.find("dialog[aria-label='Keyboard shortcuts']", visible: :all)
  end

  def page_section
    help_dialog.all("[data-role=page-shortcuts]", visible: :all).first
  end

  def global_section
    help_dialog.find("[data-role=global-shortcuts]", visible: :all)
  end

  def page_groups
    return [] unless page_section

    page_section.all("[data-role=shortcut-group]", visible: :all).map do |group|
      heading = group.all("h5", visible: :all).first
      [heading&.text(:all)&.squish, shortcut_rows(group)]
    end
  end

  def global_rows
    shortcut_rows(global_section)
  end

  def page_rows
    page_groups.flat_map(&:last)
  end

  def shortcut_rows(node)
    node.all("[data-role=shortcut-list] > div", visible: :all).map do |row|
      [
        row.find("dt", visible: :all).text(:all),
        row.find("dd kbd", visible: :all).text(:all)
      ]
    end
  end
end

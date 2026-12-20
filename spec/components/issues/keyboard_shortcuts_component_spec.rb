require "rails_helper"

RSpec.describe Issues::KeyboardShortcutsComponent, type: :component do
  def root
    page.find("[data-controller='keyboard-shortcuts']")
  end

  def action_links
    page.all("[data-palette-action]")
  end

  it "points the keys at the project's pages" do
    project = build_stubbed(:issues_project)
    component = described_class.new(project:)

    render_inline(component)

    expect(root["data-keyboard-shortcuts-new-issue-url-value"]).to eq(
      new_project_issue_path(project)
    )
    expect(root["data-keyboard-shortcuts-issues-url-value"]).to eq(
      project_path(project)
    )
    expect(root["data-keyboard-shortcuts-projects-url-value"]).to eq(
      projects_path
    )
  end

  it "points the keys at the lists when there is no project" do
    component = described_class.new(project: nil)

    render_inline(component)

    expect(root["data-keyboard-shortcuts-new-issue-url-value"]).to eq("")
    expect(root["data-keyboard-shortcuts-issues-url-value"]).to eq(
      projects_path
    )
  end

  it "ignores a project that is not saved" do
    component = described_class.new(project: build(:issues_project))

    render_inline(component)

    expect(root["data-keyboard-shortcuts-new-issue-url-value"]).to eq("")
    expect(root["data-keyboard-shortcuts-issues-url-value"]).to eq(
      projects_path
    )
  end

  it "lists the six palette actions in order with their hints" do
    project = build_stubbed(:issues_project)
    component = described_class.new(project:)

    render_inline(component)

    expect(action_links.map { it.text.squish }).to eq(
      [
        "Create Issue C",
        "Go to Issues G I",
        "Go to Projects G P",
        "Open an Issue O I",
        "Open a Project O P",
        "Create Project"
      ]
    )
    expect(action_links.map { it[:href] }).to eq(
      [
        new_project_issue_path(project),
        project_path(project),
        projects_path,
        nil,
        nil,
        new_project_path
      ]
    )
    expect(action_links.map { it["data-role"] }.uniq).to eq(
      ["palette-result"]
    )
  end

  it "lists five palette actions without Create Issue and no project" do
    component = described_class.new(project: nil)

    render_inline(component)

    expect(action_links.map { it.text.squish }).to eq(
      [
        "Go to Issues G I", "Go to Projects G P", "Open an Issue O I",
        "Open a Project O P", "Create Project"
      ]
    )
    expect(action_links.map { it[:href] }).to eq(
      [projects_path, projects_path, nil, nil, new_project_path]
    )
  end

  it "renders Open an Issue and Open a Project as command buttons" do
    render_inline(described_class.new(project: nil))

    issue_row = page.find("[data-palette-action='Open an Issue']")
    project_row = page.find("[data-palette-action='Open a Project']")
    expect(issue_row.tag_name).to eq("button")
    expect(issue_row[:type]).to eq("button")
    expect(issue_row[:commandfor]).to eq(described_class::PALETTE_ID)
    expect(issue_row[:command]).to eq("--open-issue")
    expect(issue_row["data-role"]).to eq("palette-result")
    expect(issue_row).to have_css("kbd", text: "O I")
    expect(project_row.tag_name).to eq("button")
    expect(project_row[:type]).to eq("button")
    expect(project_row[:commandfor]).to eq(described_class::PALETTE_ID)
    expect(project_row[:command]).to eq("--open-project")
    expect(project_row["data-role"]).to eq("palette-result")
    expect(project_row).to have_css("kbd", text: "O P")
  end

  it "routes the palette's command event to the shortcuts controller" do
    render_inline(described_class.new(project: nil))

    dialog = page.find("dialog##{described_class::PALETTE_ID}", visible: :all)
    expect(dialog["data-action"]).to include(
      "command->keyboard-shortcuts#command"
    )
    expect(dialog["data-action"]).to include(
      "command->command-palette#command"
    )
  end

  it "lists Add parent then Add link last for an Issue with no parent" do
    issue = build_stubbed(:issue)

    render_inline(described_class.new(project: issue.project, issue:))

    actions = action_links
    parent = actions[-2]
    expect(actions.size).to eq(8)
    expect(parent.text.squish).to eq("Add parent")
    expect(parent["data-palette-action"]).to eq("Add parent")
    expect(parent["data-role"]).to eq("palette-result")
    expect(parent[:type]).to eq("button")
    expect(parent[:commandfor]).to eq(described_class::PALETTE_ID)
    expect(parent[:command]).to eq("--add-parent")
    link = actions.last
    expect(link.text.squish).to eq("Add link")
    expect(link["data-palette-action"]).to eq("Add link")
    expect(link["data-role"]).to eq("palette-result")
    expect(link[:type]).to eq("button")
    expect(link[:commandfor]).to eq(described_class::PALETTE_ID)
    expect(link[:command]).to eq("--add-link")
    expect(page).to have_css(
      "dialog##{described_class::PALETTE_ID}[aria-label='Command palette']",
      visible: :all
    )
    expect(page).not_to have_css("[data-palette-action]", text: "Change")
  end

  it "lists Change parent and no Add parent for an Issue with a parent" do
    parent = build_stubbed(:issue)
    issue = build_stubbed(:issue, project: parent.project, parent:)

    render_inline(described_class.new(project: issue.project, issue:))

    labels = action_links.map { it["data-palette-action"] }
    expect(labels.last(2)).to eq(["Change parent", "Add link"])
    expect(labels).not_to include("Add parent")
    expect(page.find("[data-command-palette-target=chip]", visible: :all)
      .text(:all)).to eq("Change parent")
  end

  it "renders a hidden chip, hint and parent frame for an Issue" do
    issue = build_stubbed(:issue)

    render_inline(described_class.new(project: issue.project, issue:))

    dialog = page.find("dialog##{described_class::PALETTE_ID}", visible: :all)
    chip = dialog.find("[data-command-palette-target=chip]", visible: :all)
    expect(chip.text(:all)).to eq("Add parent")
    expect(chip[:hidden]).not_to be_nil
    expect(dialog["data-command-palette-parent-url-value"]).to eq(
      issue_parent_search_path(issue)
    )
    expect(dialog["data-action"]).to include(
      "command->command-palette#command"
    )
    expect(dialog["data-action"]).to include(
      "turbo:before-frame-render->command-palette#dropStaleRender"
    )
    parent_results = dialog.find(
      "[data-command-palette-target=parentResults]", visible: :all
    )
    expect(parent_results[:hidden]).not_to be_nil
    expect(parent_results).to have_css(
      "[data-command-palette-target=parentHint]",
      text: "Type to search Issues", visible: :all
    )
    expect(parent_results).to have_css(
      "turbo-frame##{Issues::ParentSearchResultsComponent::FRAME_ID}" \
        "[target='_top']",
      visible: :all
    )
  end

  it "renders a hidden Link type chip, hint and link frame for an Issue" do
    issue = build_stubbed(:issue)

    render_inline(described_class.new(project: issue.project, issue:))

    dialog = page.find("dialog##{described_class::PALETTE_ID}", visible: :all)
    chip = dialog.find("[data-command-palette-target=linkChip]", visible: :all)
    select = chip.find("select[aria-label='Link type']", visible: :all)
    options = select.all("option", visible: :all)
    expect(chip[:hidden]).not_to be_nil
    expect(chip.text(:all).squish).to start_with("Link: Blocks")
    expect(select["data-command-palette-target"]).to eq("linkType")
    expect(select["data-action"]).to eq(
      "change->command-palette#changeLinkType"
    )
    expect(options.map { [it.text(:all), it[:value]] }).to eq([
      %w[Blocks blocks], ["Blocked by", "blocked_by"], %w[Related related],
      ["Duplicate of", "duplicate_of"], ["Duplicated by", "duplicated_by"]
    ])
    expect(dialog["data-command-palette-link-url-value"]).to eq(
      issue_link_search_path(issue)
    )
    link_results = dialog.find(
      "[data-command-palette-target=linkResults]", visible: :all
    )
    expect(link_results[:hidden]).not_to be_nil
    expect(link_results).to have_css(
      "[data-command-palette-target=linkHint]",
      text: "Type to search Issues", visible: :all
    )
    expect(link_results).to have_css(
      "turbo-frame##{Issues::LinkSearchResultsComponent::FRAME_ID}" \
        "[target='_top']",
      visible: :all
    )
  end

  it "renders no chip, parent frame or parent URL without an Issue" do
    component = described_class.new(project: nil)

    render_inline(component)

    dialog = page.find("dialog##{described_class::PALETTE_ID}", visible: :all)
    expect(dialog["data-command-palette-parent-url-value"]).to be_blank
    expect(dialog).not_to have_css(
      "[data-command-palette-target=chip]", visible: :all
    )
    expect(dialog).not_to have_css(
      "[data-command-palette-target=parentResults]", visible: :all
    )
    expect(page).not_to have_css(
      "turbo-frame##{Issues::ParentSearchResultsComponent::FRAME_ID}",
      visible: :all
    )
    expect(dialog["data-command-palette-link-url-value"]).to be_blank
    expect(dialog).not_to have_css(
      "[data-command-palette-target=linkChip]", visible: :all
    )
    expect(dialog).not_to have_css(
      "[data-command-palette-target=linkResults]", visible: :all
    )
    expect(action_links.map { it["data-palette-action"] }).not_to include(
      "Add link"
    )
    expect(action_links.size).to eq(5)
  end

  it "renders the palette dialog with a labelled search field" do
    component = described_class.new(project: nil)

    render_inline(component)

    dialog = page.find("dialog[aria-label='Command palette']", visible: :all)
    expect(dialog["data-controller"]).to eq("command-palette")
    expect(dialog["data-command-palette-url-value"]).to eq(
      palette_search_path
    )
    expect(page).to have_css(
      "input[type='text'][aria-label='Search Issues and Projects']" \
        "[autofocus]",
      visible: :all
    )
    expect(page).to have_css(
      "dialog turbo-frame#command_palette_results[target='_top']",
      visible: :all
    )
  end

  it "closes dialogs and resets the palette before Turbo caches the page" do
    render_inline(described_class.new(project: nil))

    root = page.find("[data-controller='keyboard-shortcuts']", visible: :all)
    palette = page.find("dialog[aria-label='Command palette']", visible: :all)
    expect(root["data-action"].split).to eq([
      "keydown@window->keyboard-shortcuts#handle:capture",
      "turbo:before-cache@document->keyboard-shortcuts#closeDialogs"
    ])
    expect(palette["data-action"].split).to include(
      "turbo:before-cache@document->command-palette#reset"
    )
  end

  it "renders the Open an Issue dialog with its own search" do
    component = described_class.new(project: nil)

    render_inline(component)

    dialog = page.find("dialog[aria-label='Open an Issue']", visible: :all)
    expect(dialog["data-controller"]).to eq("command-palette")
    expect(dialog["data-keyboard-shortcuts-target"]).to eq("openIssue")
    expect(dialog["data-command-palette-url-value"]).to eq(
      open_issue_search_path
    )
    expect(dialog).to have_css(
      "input[type='text'][aria-label='Search Issues'][autofocus]" \
        "[placeholder='Search Issues…'][data-command-palette-target='query']",
      visible: :all
    )
    expect(dialog).to have_css(
      "turbo-frame#open_issue_results[target='_top']", visible: :all
    )
    expect(dialog).not_to have_css("[data-palette-action]", visible: :all)
    expect(dialog["data-action"].split.sort).to eq([
      "close->command-palette#reset",
      "keyboard-shortcuts:open-issue->command-palette#load",
      "turbo:before-cache@document->command-palette#reset",
      "turbo:before-frame-render->command-palette#dropStaleRender",
      "turbo:frame-load->command-palette#frameLoaded"
    ])
  end

  it "renders the Open a Project dialog with its own filter" do
    render_inline(described_class.new(project: nil))

    dialog = page.find("dialog[aria-label='Open a Project']", visible: :all)
    expect(dialog["data-controller"]).to eq("command-palette")
    expect(dialog["data-keyboard-shortcuts-target"]).to eq("openProject")
    expect(dialog["data-command-palette-url-value"]).to eq(
      open_project_search_path
    )
    expect(dialog).to have_css(
      "input[type='text'][aria-label='Search Projects'][autofocus]" \
        "[autocomplete='off']" \
        "[placeholder='Search Projects…']" \
        "[data-command-palette-target='query']",
      visible: :all
    )
    expect(dialog).to have_css(
      "turbo-frame#open_project_results[target='_top']", visible: :all
    )
    expect(dialog).not_to have_css("[data-palette-action]", visible: :all)
    expect(dialog["data-action"].split.sort).to eq([
      "close->command-palette#reset",
      "keyboard-shortcuts:open-project->command-palette#load",
      "turbo:before-cache@document->command-palette#reset",
      "turbo:before-frame-render->command-palette#dropStaleRender",
      "turbo:frame-load->command-palette#frameLoaded"
    ])
  end

  it "renders the shortcuts dialog in order with a close button" do
    component = described_class.new(
      project: build_stubbed(:issues_project), navigation: :board
    )

    render_inline(component)

    dialog = page.find("dialog[aria-label='Keyboard shortcuts']", visible: :all)
    rows = dialog.all("[data-role=shortcut-list] dt", visible: :all)
    labels = dialog.all("[data-role=shortcut-list] dd", visible: :all)
    expect(dialog).to have_css("h3", text: "Keyboard shortcuts", visible: :all)
    expect(rows.map { it.text(:all) }).to eq(
      [
        "⌘K or Ctrl K", "C", "G then I", "G then P", "O then I", "O then P",
        "Ctrl N or Ctrl J", "Ctrl P or Ctrl K", "J", "K", "H", "L", "Enter",
        "B", "U", "?"
      ]
    )
    expect(labels.map { it.text(:all) }).to eq(
      [
        "Open the command palette", "Create an Issue", "Go to Issues",
        "Go to Projects", "Open an Issue", "Open a Project",
        "Move down in a menu", "Move up in a menu", "Focus the next Issue",
        "Focus the previous Issue",
        "Focus the Issue in the previous column",
        "Focus the Issue in the next column", "Open the focused Issue",
        "Show the Issues that block this Issue",
        "Show the Sub-issues of this Issue", "Show keyboard shortcuts"
      ]
    )
    expect(dialog).to have_css("form[method='dialog'] button", visible: :all)
  end

  it "leaves the C row out of the shortcuts dialog with no project" do
    component = described_class.new(project: nil)

    render_inline(component)

    dialog = page.find("dialog[aria-label='Keyboard shortcuts']", visible: :all)
    rows = dialog.all("[data-role=shortcut-list] dt", visible: :all)
    labels = dialog.all("[data-role=shortcut-list] dd", visible: :all)
    expect(rows.map { it.text(:all) }).to eq(
      [
        "⌘K or Ctrl K", "G then I", "G then P", "O then I", "O then P",
        "Ctrl N or Ctrl J", "Ctrl P or Ctrl K", "?"
      ]
    )
    expect(labels.map { it.text(:all) }).not_to include("Create an Issue")
    expect(labels.size).to eq(8)
  end

  it "lists the S row after C and names the trigger when given one" do
    project = build_stubbed(:issues_project)
    component = described_class.new(
      project:, status_menu_trigger_id: "issue_1_status_trigger",
      navigation: :board
    )

    render_inline(component)

    dialog = page.find("dialog[aria-label='Keyboard shortcuts']", visible: :all)
    rows = dialog.all("[data-role=shortcut-list] dt", visible: :all)
    labels = dialog.all("[data-role=shortcut-list] dd", visible: :all)
    expect(root["data-keyboard-shortcuts-status-menu-trigger-id-value"])
      .to eq("issue_1_status_trigger")
    expect(rows.map { it.text(:all) }).to eq(
      [
        "⌘K or Ctrl K", "C", "S", "G then I", "G then P", "O then I",
        "O then P", "Ctrl N or Ctrl J", "Ctrl P or Ctrl K", "J", "K", "H",
        "L", "Enter", "B", "U", "?"
      ]
    )
    expect(labels.map { it.text(:all) }[2]).to eq("Change status")
  end

  it "leaves the S row out and the trigger empty without a trigger id" do
    project = build_stubbed(:issues_project)

    render_inline(described_class.new(project:))

    dialog = page.find("dialog[aria-label='Keyboard shortcuts']", visible: :all)
    rows = dialog.all("[data-role=shortcut-list] dt", visible: :all)
    expect(rows.map { it.text(:all) }).to include("C")
    expect(rows.map { it.text(:all) }).not_to include("S")
    expect(root["data-keyboard-shortcuts-status-menu-trigger-id-value"])
      .to eq("")
  end

  it "keeps the S row and drops the C row with no project" do
    component = described_class.new(
      project: nil, status_menu_trigger_id: "issue_1_status_trigger"
    )

    render_inline(component)

    dialog = page.find("dialog[aria-label='Keyboard shortcuts']", visible: :all)
    rows = dialog.all("[data-role=shortcut-list] dt", visible: :all)
    expect(rows.map { it.text(:all) }).to include("S")
    expect(rows.map { it.text(:all) }).not_to include("C")
  end

  it "lists the L row after S and names the Label menu trigger" do
    project = build_stubbed(:issues_project)
    component = described_class.new(
      project:, status_menu_trigger_id: "issue_1_status_trigger",
      label_menu_trigger_id: "issue_1_label_trigger", navigation: :issue
    )

    render_inline(component)

    dialog = page.find("dialog[aria-label='Keyboard shortcuts']", visible: :all)
    rows = dialog.all("[data-role=shortcut-list] dt", visible: :all)
    labels = dialog.all("[data-role=shortcut-list] dd", visible: :all)
    expect(root["data-keyboard-shortcuts-label-menu-trigger-id-value"])
      .to eq("issue_1_label_trigger")
    expect(rows.map { it.text(:all) }).to eq(
      [
        "⌘K or Ctrl K", "C", "S", "L", "G then I", "G then P", "O then I",
        "O then P", "Ctrl N or Ctrl J", "Ctrl P or Ctrl K", "?"
      ]
    )
    expect(labels.map { it.text(:all) }[2..3])
      .to eq(["Change status", "Change labels"])
  end

  it "keeps the L row without a Status menu trigger id" do
    project = build_stubbed(:issues_project)
    component = described_class.new(
      project:, label_menu_trigger_id: "issue_1_label_trigger"
    )

    render_inline(component)

    dialog = page.find("dialog[aria-label='Keyboard shortcuts']", visible: :all)
    rows = dialog.all("[data-role=shortcut-list] dt", visible: :all)
    expect(rows.map { it.text(:all) }).to include("L")
    expect(rows.map { it.text(:all) }).not_to include("S")
  end

  it "leaves the L row out and the trigger empty without a trigger id" do
    project = build_stubbed(:issues_project)

    render_inline(described_class.new(project:, navigation: :board))

    dialog = page.find("dialog[aria-label='Keyboard shortcuts']", visible: :all)
    labels = dialog.all("[data-role=shortcut-list] dd", visible: :all)
    expect(labels.map { it.text(:all) }).to include("Create an Issue")
    expect(labels.map { it.text(:all) }).not_to include("Change labels")
    expect(root["data-keyboard-shortcuts-label-menu-trigger-id-value"])
      .to eq("")
  end

  it "lists no navigation rows for the issue navigation" do
    project = build_stubbed(:issues_project)

    render_inline(described_class.new(project:, navigation: :issue))

    dialog = page.find("dialog[aria-label='Keyboard shortcuts']", visible: :all)
    rows = dialog.all("[data-role=shortcut-list] dt", visible: :all)
    expect(rows.map { it.text(:all) }).to eq(
      [
        "⌘K or Ctrl K", "C", "G then I", "G then P", "O then I", "O then P",
        "Ctrl N or Ctrl J", "Ctrl P or Ctrl K", "?"
      ]
    )
  end

  it "lists the Project rows for the Projects index" do
    component = described_class.new(project: nil, navigation: :projects)

    render_inline(component)

    dialog = page.find("dialog[aria-label='Keyboard shortcuts']", visible: :all)
    rows = dialog.all("[data-role=shortcut-list] dt", visible: :all)
    labels = dialog.all("[data-role=shortcut-list] dd", visible: :all)
    expect(rows.map { it.text(:all) }).to eq(
      [
        "⌘K or Ctrl K", "G then I", "G then P", "O then I", "O then P",
        "Ctrl N or Ctrl J", "Ctrl P or Ctrl K", "J", "K", "Enter", "?"
      ]
    )
    expect(labels.map { it.text(:all) }).to eq(
      [
        "Open the command palette", "Go to Issues", "Go to Projects",
        "Open an Issue", "Open a Project", "Move down in a menu",
        "Move up in a menu", "Focus the next Project",
        "Focus the previous Project", "Open the focused Project",
        "Show keyboard shortcuts"
      ]
    )
  end

  it "lists the copy rows after S and fills the values for an Issue" do
    issue = build_stubbed(:issue)
    component = described_class.new(
      project: issue.project, issue:, status_menu_trigger_id: "trigger",
      navigation: :board
    )

    render_inline(component)

    dialog = page.find("dialog[aria-label='Keyboard shortcuts']", visible: :all)
    rows = dialog.all("[data-role=shortcut-list] dt", visible: :all)
      .map { it.text(:all) }
    labels = dialog.all("[data-role=shortcut-list] dd", visible: :all)
      .map { it.text(:all) }
    expect(rows.first(6)).to eq(
      [
        "⌘K or Ctrl K", "C", "S", "⌘. or Ctrl .", "⌘⇧. or Ctrl Shift .",
        "G then I"
      ]
    )
    expect(labels[3..4]).to eq(["Copy Issue identifier", "Copy Branch name"])
    expect(rows[rows.index("O then I") + 1]).to eq("O then P")
    expect(labels[rows.index("O then P")]).to eq("Open a Project")
    expect(root["data-keyboard-shortcuts-issue-identifier-value"])
      .to eq(issue.identifier)
    expect(root["data-keyboard-shortcuts-branch-name-value"])
      .to eq(issue.branch_name)
    expect(action_links.map { it.text.squish }).not_to include(
      a_string_matching(/Copy/)
    )
  end

  it "leaves the copy rows out and the values empty with no Issue" do
    project = build_stubbed(:issues_project)

    render_inline(described_class.new(project:, navigation: :board))

    dialog = page.find("dialog[aria-label='Keyboard shortcuts']", visible: :all)
    rows = dialog.all("[data-role=shortcut-list] dt", visible: :all)
      .map { it.text(:all) }
    expect(rows).to include("C", "G then I")
    expect(rows).not_to include("⌘. or Ctrl .", "⌘⇧. or Ctrl Shift .")
    expect(root["data-keyboard-shortcuts-issue-identifier-value"]).to eq("")
    expect(root["data-keyboard-shortcuts-branch-name-value"]).to eq("")
  end

  it "words the copy rows for the focused Issue on the Board" do
    project = build_stubbed(:issues_project)

    render_inline(
      described_class.new(project:, navigation: :board, board: true)
    )

    dialog = page.find("dialog[aria-label='Keyboard shortcuts']", visible: :all)
    rows = dialog.all("[data-role=shortcut-list] dt", visible: :all)
      .map { it.text(:all) }
    labels = dialog.all("[data-role=shortcut-list] dd", visible: :all)
      .map { it.text(:all) }
    expect(rows.first(6)).to eq(
      [
        "⌘K or Ctrl K", "C", "⌘. or Ctrl .", "⌘⇧. or Ctrl Shift .",
        "G then I", "G then P"
      ]
    )
    expect(labels[2..3]).to eq(
      [
        "Copy the focused Issue's identifier",
        "Copy the focused Issue's Branch name"
      ]
    )
    expect(root["data-keyboard-shortcuts-issue-identifier-value"]).to eq("")
    expect(root["data-keyboard-shortcuts-branch-name-value"]).to eq("")
  end

  it "puts the Issue wording, once, on an Issue page that is a Board" do
    issue = build_stubbed(:issue)

    render_inline(
      described_class.new(
        project: issue.project, issue:, navigation: :board, board: true
      )
    )

    labels = page.all("[data-role=shortcut-list] dd", visible: :all)
      .map { it.text(:all) }
    expect(labels.grep(/Copy/)).to eq(
      ["Copy Issue identifier", "Copy Branch name"]
    )
  end

  it "raises on an unknown navigation" do
    expect { described_class.new(project: nil, navigation: :labels) }
      .to raise_error(KeyError)
  end
end

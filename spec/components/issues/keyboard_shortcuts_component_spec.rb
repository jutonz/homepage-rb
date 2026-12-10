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

  it "lists the four palette actions in order with their hints" do
    project = build_stubbed(:issues_project)
    component = described_class.new(project:)

    render_inline(component)

    expect(action_links.map { it.text.squish }).to eq(
      [
        "Create Issue C",
        "Go to Issues G I",
        "Go to Projects G P",
        "Create Project"
      ]
    )
    expect(action_links.map { it[:href] }).to eq(
      [
        new_project_issue_path(project),
        project_path(project),
        projects_path,
        new_project_path
      ]
    )
    expect(action_links.map { it["data-role"] }.uniq).to eq(
      ["palette-result"]
    )
  end

  it "lists three palette actions without Create Issue and no project" do
    component = described_class.new(project: nil)

    render_inline(component)

    expect(action_links.map { it.text.squish }).to eq(
      ["Go to Issues G I", "Go to Projects G P", "Create Project"]
    )
    expect(action_links.map { it[:href] }).to eq(
      [projects_path, projects_path, new_project_path]
    )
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
        "⌘K or Ctrl K", "C", "G then I", "G then P", "O then I", "J", "K",
        "H", "L", "Enter", "?"
      ]
    )
    expect(labels.map { it.text(:all) }).to eq(
      [
        "Open the command palette", "Create an Issue", "Go to Issues",
        "Go to Projects", "Open an Issue", "Focus the next Issue",
        "Focus the previous Issue",
        "Focus the Issue in the previous column",
        "Focus the Issue in the next column", "Open the focused Issue",
        "Show keyboard shortcuts"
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
        "⌘K or Ctrl K", "G then I", "G then P", "O then I", "?"
      ]
    )
    expect(labels.map { it.text(:all) }).not_to include("Create an Issue")
    expect(labels.size).to eq(5)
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
        "⌘K or Ctrl K", "C", "S", "G then I", "G then P", "O then I", "J",
        "K", "H", "L", "Enter", "?"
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

  it "lists the Project rows for the Projects index" do
    component = described_class.new(project: nil, navigation: :projects)

    render_inline(component)

    dialog = page.find("dialog[aria-label='Keyboard shortcuts']", visible: :all)
    rows = dialog.all("[data-role=shortcut-list] dt", visible: :all)
    labels = dialog.all("[data-role=shortcut-list] dd", visible: :all)
    expect(rows.map { it.text(:all) }).to eq(
      [
        "⌘K or Ctrl K", "G then I", "G then P", "O then I", "J", "K",
        "Enter", "?"
      ]
    )
    expect(labels.map { it.text(:all) }).to eq(
      [
        "Open the command palette", "Go to Issues", "Go to Projects",
        "Open an Issue", "Focus the next Project",
        "Focus the previous Project", "Open the focused Project",
        "Show keyboard shortcuts"
      ]
    )
  end

  it "raises on an unknown navigation" do
    expect { described_class.new(project: nil, navigation: :labels) }
      .to raise_error(KeyError)
  end
end

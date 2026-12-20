require "rails_helper"

RSpec.describe "Issues keyboard shortcuts", type: :request do
  def shortcuts_root
    page.find("[data-controller='keyboard-shortcuts']", visible: :all)
  end

  def copy_values
    [
      shortcuts_root["data-keyboard-shortcuts-issue-identifier-value"],
      shortcuts_root["data-keyboard-shortcuts-branch-name-value"]
    ]
  end

  def copy_row_keys
    ["⌘. or Ctrl .", "⌘⇧. or Ctrl Shift ."]
  end

  def copy_rows
    page.all("[data-role=shortcut-list] dt", visible: :all)
      .map { it.text(:all) }
      .select { copy_row_keys.include?(it) }
  end

  it "gives the Board the focused-Issue copy rows and no values" do
    user = create(:user)
    project = create(:issues_project, user:)
    login_as(user)

    get(project_path(project))

    expect(copy_values).to eq(["", ""])
    expect(copy_rows).to eq(copy_row_keys)
  end

  it "gives the Issue page both copy values and no other page any" do
    user = create(:user)
    issue = create(:issue, user:)
    login_as(user)
    others = [
      edit_issue_path(issue), edit_project_path(issue.project),
      projects_path, new_project_issue_path(issue.project), labels_path
    ]

    get(issue_path(issue))
    on_issue = copy_values
    on_issue_rows = copy_rows
    others_values = others.map do |path|
      get(path)
      [copy_values, copy_rows]
    end

    expect(on_issue).to eq([issue.identifier, issue.branch_name])
    expect(on_issue_rows).to eq(copy_row_keys)
    expect(others_values).to all(eq([["", ""], []]))
  end

  it "keeps both copy values after a failed comment or link save" do
    user = create(:user)
    issue = create(:issue, user:)
    login_as(user)

    post(issue_comments_path(issue), params: {comment: {body: " "}})
    after_comment = [response.status, copy_values]
    post(issue_links_path(issue), params: {link: {type: "blocks"}})
    after_link = [response.status, copy_values]

    expected = [422, [issue.identifier, issue.branch_name]]
    expect(after_comment).to eq(expected)
    expect(after_link).to eq(expected)
  end

  it "renders on every Issues page with its Open a Project dialog" do
    user = create(:user)
    issue = create(:issue, user:)
    project = issue.project
    label = create(:issues_label, user:)
    login_as(user)
    paths = [
      projects_path, new_project_path, project_path(project),
      edit_project_path(project), new_project_issue_path(project),
      issue_path(issue),
      edit_issue_path(issue), labels_path, new_label_path,
      edit_label_path(label)
    ]

    open_project = "dialog[data-keyboard-shortcuts-target=openProject]" \
      "[data-controller=command-palette]"

    counts = paths.map do |path|
      get(path)
      [
        page.all("[data-controller='keyboard-shortcuts']", visible: :all),
        page.all(open_project, visible: :all)
      ].map(&:size)
    end

    expect(counts).to eq([[1, 1]] * paths.size)
  end

  it "offers the parent and link actions on the Issue page only" do
    user = create(:user)
    issue = create(:issue, user:)
    project = issue.project
    login_as(user)
    others = [
      project_path(project), projects_path, edit_issue_path(issue),
      new_project_issue_path(project)
    ]

    get(issue_path(issue))
    on_issue = page.all("[data-palette-action]", visible: :all)
      .map { it["data-palette-action"] }
    others_actions = others.map do |path|
      get(path)
      expect(page).to have_css(
        "dialog##{Issues::KeyboardShortcutsComponent::PALETTE_ID}",
        visible: :all
      )
      page.all("[data-palette-action]", visible: :all)
        .map { it["data-palette-action"] }
    end

    expect(on_issue.last(2)).to eq(["Add parent", "Add link"])
    others_actions.each do |actions|
      expect(actions).not_to include("Add parent", "Change parent", "Add link")
      expect(actions).to include("Go to Projects")
    end
  end

  it "names Change parent on the page of an Issue with a parent" do
    user = create(:user)
    parent = create(:issue, user:)
    issue = create(:issue, user:, project: parent.project, parent:)
    login_as(user)

    get(issue_path(issue))

    actions = page.all("[data-palette-action]", visible: :all)
      .map { it["data-palette-action"] }
    expect(actions.last(2)).to eq(["Change parent", "Add link"])
    expect(actions).not_to include("Add parent")
  end

  it "ties a project page to its project" do
    user = create(:user)
    project = create(:issues_project, user:)
    login_as(user)

    get(project_path(project))

    expect(shortcuts_root["data-keyboard-shortcuts-issues-url-value"]).to eq(
      project_path(project)
    )
    expect(
      shortcuts_root["data-keyboard-shortcuts-new-issue-url-value"]
    ).to eq(new_project_issue_path(project))
  end

  it "ties an issue page to the issue's project" do
    user = create(:user)
    issue = create(:issue, user:)
    login_as(user)

    get(issue_path(issue))

    expect(shortcuts_root["data-keyboard-shortcuts-issues-url-value"]).to eq(
      project_path(issue.project)
    )
  end

  it "names the Status pill for S on the Issue page" do
    user = create(:user)
    issue = create(:issue, user:)
    login_as(user)
    key = "data-keyboard-shortcuts-status-menu-trigger-id-value"

    get(issue_path(issue))

    expect(shortcuts_root[key])
      .to eq(Issues::StatusMenuComponent.trigger_id(issue))
    expect(page.all("dt", text: /\AS\z/, visible: :all).size).to eq(1)
  end

  it "leaves the trigger empty and S out of help on other pages" do
    user = create(:user)
    issue = create(:issue, user:)
    project = issue.project
    login_as(user)
    key = "data-keyboard-shortcuts-status-menu-trigger-id-value"
    others = [
      project_path(project), edit_project_path(project), edit_issue_path(issue),
      new_project_issue_path(project), projects_path, labels_path
    ]

    elsewhere = others.map do |path|
      get(path)
      [
        shortcuts_root[key],
        page.all("dt", text: /\AS\z/, visible: :all).size
      ]
    end

    expect(elsewhere).to eq([["", 0]] * others.size)
  end

  it "keeps the Status pill id the shortcut names on the Issue page" do
    user = create(:user)
    issue = create(:issue, user:)
    login_as(user)

    get(issue_path(issue))

    id = shortcuts_root["data-keyboard-shortcuts-status-menu-trigger-id-value"]
    expect(page).to have_css("button##{id}[aria-label='Change status']")
  end

  it "ties the new Issue page to its project" do
    user = create(:user)
    project = create(:issues_project, user:)
    login_as(user)

    get(new_project_issue_path(project))

    expect(shortcuts_root["data-keyboard-shortcuts-issues-url-value"]).to eq(
      project_path(project)
    )
    expect(
      shortcuts_root["data-keyboard-shortcuts-new-issue-url-value"]
    ).to eq(new_project_issue_path(project))
  end

  it "ties the C key to the project on each page that has one" do
    user = create(:user)
    issue = create(:issue, user:)
    project = issue.project
    login_as(user)
    paths = [
      project_path(project), edit_project_path(project), issue_path(issue),
      edit_issue_path(issue), new_project_issue_path(project)
    ]

    urls = paths.map do |path|
      get(path)
      shortcuts_root["data-keyboard-shortcuts-new-issue-url-value"]
    end

    expect(urls).to eq([new_project_issue_path(project)] * paths.size)
  end

  it "gives the C key no address on a page with no project" do
    user = create(:user)
    label = create(:issues_label, user:)
    create(:issues_project, user:)
    login_as(user)
    paths = [
      projects_path, new_project_path, labels_path, new_label_path,
      edit_label_path(label)
    ]

    urls = paths.map do |path|
      get(path)
      [
        response.status,
        shortcuts_root["data-keyboard-shortcuts-new-issue-url-value"],
        page.all("[data-palette-action]", visible: :all).map { it.text(:all) }
      ]
    end

    expect(urls.map(&:first)).to eq([200] * paths.size)
    expect(urls.map { it[1] }).to eq([""] * paths.size)
    expect(urls.flat_map(&:last)).not_to include("Create Issue C")
  end

  it "ties the projects index to no project" do
    user = create(:user)
    create(:issues_project, user:)
    login_as(user)

    get(projects_path)

    expect(shortcuts_root["data-keyboard-shortcuts-issues-url-value"]).to eq(
      projects_path
    )
    expect(
      shortcuts_root["data-keyboard-shortcuts-new-issue-url-value"]
    ).to eq("")
  end

  it "renders nowhere outside the Issues pages" do
    user = create(:user)
    create(:issue, user:)
    login_as(user)

    get(projects_path)
    on_issues = page.has_css?(
      "[data-controller='keyboard-shortcuts']", visible: :all
    )
    off_issues = [home_path, galleries_path].map do |path|
      get(path)
      page.has_css?("[data-controller='keyboard-shortcuts']", visible: :all)
    end

    expect(on_issues).to be(true)
    expect(off_issues).to eq([false, false])
  end

  it "marks the project's issue cards as Board cards" do
    user = create(:user)
    project = create(:issues_project, user:)
    create_list(:issue, 2, user:, project:)
    login_as(user)

    get(project_path(project))

    expect(page).to have_css("[data-controller~='issue-board']")
    expect(page).to have_css(
      "[data-controller~='issue-board'] [data-role=issue]", count: 2
    )
  end

  it "has no Board controller on the projects index" do
    user = create(:user)
    create(:issues_project, user:)
    login_as(user)

    get(projects_path)

    expect(page).not_to have_css("[data-controller~='issue-board']")
    expect(page).to have_css("[data-role=project]")
  end

  it "lists navigation rows by page" do
    user = create(:user)
    issue = create(:issue, user:)
    project = issue.project
    label = create(:issues_label, user:)
    login_as(user)
    paths = {
      projects: projects_path, new_project: new_project_path,
      board: project_path(project), edit_project: edit_project_path(project),
      new_issue: new_project_issue_path(project), issue: issue_path(issue),
      edit_issue: edit_issue_path(issue), labels: labels_path,
      new_label: new_label_path, edit_label: edit_label_path(label)
    }
    navigation = Issues::KeyboardShortcutsComponent::NAVIGATION_SHORTCUTS
    navigation_rows = navigation.values.flatten(1)
    board = navigation.fetch(:board).map(&:first)

    keys = paths.transform_values do |path|
      get(path)
      rows = page.all("[data-role=shortcut-list] dt", visible: :all)
        .map { it.text(:all) }
      labels = page.all("[data-role=shortcut-list] dd", visible: :all)
        .map { it.text(:all) }
      rows.zip(labels).select { navigation_rows.include?(it) }.map(&:first)
    end

    expect(keys).to eq(
      projects: %w[J K Enter], new_project: [], board:, edit_project: board,
      new_issue: board, issue: [], edit_issue: board, labels: [],
      new_label: [], edit_label: []
    )
  end

  it "lists the L row after S and names the Label menu trigger" do
    user = create(:user)
    issue = create(:issue, user:)
    login_as(user)

    get(issue_path(issue))

    rows = page.all("[data-role=shortcut-list] dt", visible: :all)
      .map { it.text(:all) }
    labels = page.all("[data-role=shortcut-list] dd", visible: :all)
      .map { it.text(:all) }
    value =
      shortcuts_root["data-keyboard-shortcuts-label-menu-trigger-id-value"]
    expect(rows.index("L")).to eq(rows.index("S") + 1)
    expect(labels[rows.index("L")]).to eq("Change labels")
    expect(value).to eq(Issues::LabelMenuComponent.trigger_id(issue))
  end

  it "leaves the trigger empty and L out of help on other pages" do
    user = create(:user)
    issue = create(:issue, user:)
    project = issue.project
    login_as(user)
    key = "data-keyboard-shortcuts-label-menu-trigger-id-value"
    others = [
      project_path(project), edit_issue_path(issue),
      new_project_issue_path(project), edit_project_path(project)
    ]

    elsewhere = others.map do |path|
      get(path)
      [
        shortcuts_root[key],
        page.all("dd", text: "Change labels", visible: :all).size
      ]
    end

    expect(elsewhere).to eq([["", 0]] * others.size)
  end
end

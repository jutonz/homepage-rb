require "rails_helper"

RSpec.describe "Issues keyboard shortcuts", type: :request do
  include ShortcutHelpHelpers

  def shortcuts_root
    page.find("[data-controller='keyboard-shortcuts']", visible: :all)
  end

  def copy_values
    [
      shortcuts_root["data-keyboard-shortcuts-issue-identifier-value"],
      shortcuts_root["data-keyboard-shortcuts-branch-name-value"]
    ]
  end

  def copy_labels
    page_rows.map(&:first).grep(/\ACopy/)
  end

  it "lists the Global shortcuts and no other row on every Issues page" do
    user = create(:user)
    issue = create(:issue, user:)
    project = issue.project
    label = create(:issues_label, user:)
    login_as(user)
    paths = [
      project_path(project), issue_path(issue), projects_path,
      new_project_path, edit_project_path(project),
      new_project_issue_path(project), edit_issue_path(issue), labels_path,
      new_label_path, edit_label_path(label)
    ]

    rows = paths.map do |path|
      get(path)
      global_rows
    end

    expect(rows).to eq([global_help_rows] * paths.size)
  end

  it "leaves out the page section where no Page shortcut works" do
    user = create(:user)
    label = create(:issues_label, user:)
    login_as(user)
    paths = [
      labels_path, new_label_path, edit_label_path(label), new_project_path
    ]

    sections = paths.map do |path|
      get(path)
      [
        page_section,
        page.has_css?("#page_shortcuts_heading", visible: :all),
        global_rows.size
      ]
    end

    expect(sections).to eq([[nil, false, 6]] * paths.size)
  end

  it "gives the Board its groups and no copy values" do
    user = create(:user)
    project = create(:issues_project, user:)
    login_as(user)

    get(project_path(project))

    expect(page_groups).to eq(board_page_groups)
    expect(copy_values).to eq(["", ""])
  end

  it "gives the Issue page its rows and both copy values" do
    user = create(:user)
    issue = create(:issue, user:)
    login_as(user)

    get(issue_path(issue))

    expect(page_groups).to eq(issue_page_groups)
    expect(copy_values).to eq([issue.identifier, issue.branch_name])
  end

  it "gives no other page a copy row or a copy value" do
    user = create(:user)
    issue = create(:issue, user:)
    login_as(user)
    others = [
      edit_issue_path(issue), edit_project_path(issue.project),
      projects_path, new_project_issue_path(issue.project), labels_path
    ]

    seen = others.map do |path|
      get(path)
      [copy_values, copy_labels, global_rows.size]
    end

    expect(seen).to eq([[["", ""], [], 6]] * others.size)
  end

  it "keeps the Issue page's rows and values after a failed Comment save" do
    user = create(:user)
    issue = create(:issue, user:)
    login_as(user)

    post(issue_comments_path(issue), params: {comment: {body: " "}})

    expect(response.status).to eq(422)
    expect(page_groups).to eq(issue_page_groups)
    expect(copy_values).to eq([issue.identifier, issue.branch_name])
  end

  it "keeps the Issue page's rows and values after a failed Link save" do
    user = create(:user)
    issue = create(:issue, user:)
    login_as(user)

    post(issue_links_path(issue), params: {link: {type: "blocks"}})

    expect(response.status).to eq(422)
    expect(page_groups).to eq(issue_page_groups)
    expect(copy_values).to eq([issue.identifier, issue.branch_name])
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
    expect(page_rows.count { it.last == "S" }).to eq(1)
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
        page_rows.count { it.last == "S" },
        global_rows.size
      ]
    end

    expect(elsewhere).to eq([["", 0, 6]] * others.size)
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

  it "gives the Projects index its Project rows and nothing else" do
    user = create(:user)
    create(:issues_project, user:)
    login_as(user)

    get(projects_path)

    expect(page_groups).to eq(project_help_groups)
    expect(page_rows.map(&:last)).not_to include("C", "Ctrl N or Ctrl J")
  end

  it "gives the pages with a Project but no Board only the C row" do
    user = create(:user)
    issue = create(:issue, user:)
    project = issue.project
    login_as(user)
    paths = [
      edit_project_path(project), new_project_issue_path(project),
      edit_issue_path(issue)
    ]

    groups = paths.map do |path|
      get(path)
      page_groups
    end

    expect(groups).to eq([only_create_groups] * paths.size)
  end

  it "lists the L row after S and names the Label menu trigger" do
    user = create(:user)
    issue = create(:issue, user:)
    login_as(user)

    get(issue_path(issue))

    keys = page_rows.map(&:last)
    value =
      shortcuts_root["data-keyboard-shortcuts-label-menu-trigger-id-value"]
    expect(keys.index("L")).to eq(keys.index("S") + 1)
    expect(page_rows.assoc("Change labels")).to eq(["Change labels", "L"])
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
        page_rows.count { it.first == "Change labels" },
        global_rows.size
      ]
    end

    expect(elsewhere).to eq([["", 0, 6]] * others.size)
  end
end

require "rails_helper"

RSpec.describe Issues::BoardComponent, type: :component do
  def columns
    page.all("[data-role=board-column]")
  end

  it "renders a labelled column for each status in order" do
    component = described_class.new(
      project: build_stubbed(:issues_project), issues: []
    )

    render_inline(component)

    expect(columns.map { it["aria-label"] }).to eq(
      ["Backlog", "Ready", "In Progress", "In Review", "Done", "Cancelled"]
    )
    headings = columns.map { it.find("h2") }
    expect(headings.map { it.text(normalize_ws: true) }).to eq(
      columns.map { it["aria-label"] }
    )
    expect(headings.map { it["aria-label"] }).to all(be_nil)
    targets = page.all("[data-issue-board-target=column]")
    expect(targets.map { it["data-status"] }).to eq(Issue.statuses.keys)
    expect(columns.map { it.all("h2 svg").size }).to eq([1] * 6)
    icons = columns.map { it.find("h2 svg") }
    expect(icons.map { it["data-status-icon"] }).to eq(Issue.statuses.keys)
    expect(icons.map { it["aria-hidden"] }).to eq(["true"] * 6)
    expect(page).not_to have_css("[data-role=issue]")
  end

  it "puts a labelled plus after each heading, in the heading row" do
    project = build_stubbed(:issues_project)
    component = described_class.new(project:, issues: [])

    render_inline(component)

    rows = columns.map { it.find("h2").find(:xpath, "..") }
    links = rows.map { it.find("a") }
    labels = columns.map { it["aria-label"] }
    expect(links.map { it["aria-label"] }).to eq(
      labels.map { "New Issue in #{it}" }
    )
    expect(links.map { it["title"] }).to eq(labels.map { "New Issue in #{it}" })
    expect(links.map { it["href"] }).to eq(
      Issue.statuses.keys.map {
        new_project_issue_path(project, issue: {status: it})
      }
    )
    expect(rows.map { it.all("a").size }).to eq([1] * 6)
    expect(rows.map { it.all("h2 a").size }).to eq([0] * 6)
    expect(page).not_to have_css("h2 a")
    expect(page).not_to have_css("[data-issue-board-target=column] a")
    expect(page).not_to have_css("a[data-role=issue]")
    expect(page).to have_css("a[aria-label^='New Issue in']", count: 6)
  end

  it "draws the plus as a muted hidden-from-readers icon with a focus ring" do
    project = build_stubbed(:issues_project)
    component = described_class.new(project:, issues: [])

    render_inline(component)

    link = page.first("a[aria-label='New Issue in Ready']")
    expect(link[:class].split).to include(
      "ml-auto", "shrink-0", "text-fg-muted", "hover:text-fg",
      "focus-visible:ring-2", "focus-visible:ring-sky-500"
    )
    icon = link.find("svg")
    expect(icon["aria-hidden"]).to eq("true")
    expect(icon[:class].split).to include("size-4")
    expect(page).to have_css("a svg", count: 6)
  end

  it "puts each card in the column of its status, in the given order" do
    project = build_stubbed(:issues_project, key: "P1")
    first = build_stubbed(
      :issue, project:, number: 1, title: "First", labels: []
    )
    second = build_stubbed(
      :issue, project:, number: 2, title: "Second", labels: []
    )
    done = build_stubbed(
      :issue, project:, number: 3, title: "Third", status: :done, labels: []
    )
    component = described_class.new(project:, issues: [first, done, second])

    render_inline(component)

    backlog = page.find("[data-status=backlog]")
    closed = page.find("[data-status=done]")
    expect(backlog.all("[data-role=issue]").map { it.text.squish }).to eq(
      ["P1-1 First", "P1-2 Second"]
    )
    expect(closed.all("[data-role=issue]").map { it.text.squish }).to eq(
      ["P1-3 Third"]
    )
    expect(page.find("[data-status=ready]")).not_to have_css(
      "[data-role=issue]"
    )
    headings = page.all("[data-role=board-column] h2")
    expect(headings.map { it.find("svg")["data-status-icon"] }).to eq(
      Issue.statuses.keys
    )
    expect(page).not_to have_css("[data-role=issue] svg")
  end

  it "gives each card its id, links and no browser drag" do
    project = build_stubbed(:issues_project, key: "P1")
    issue = build_stubbed(
      :issue, project:, number: 1, title: "First", labels: []
    )
    component = described_class.new(project:, issues: [issue])

    render_inline(component)

    card = page.find("[data-role=issue]")
    expect(card["data-issue-id"]).to eq(issue.id.to_s)
    expect(card["data-position-url"]).to eq(issue_position_path(issue))
    expect(card["href"]).to eq(issue_path(issue))
    expect(card["draggable"]).to eq("false")
    expect(card).to have_css("span.text-fg-muted", text: "P1-1")
  end

  it "shows each card's own Labels in a list after its title" do
    project = build_stubbed(:issues_project, key: "P1")
    bug = build_stubbed(:issues_label, name: "Bug")
    ui = build_stubbed(:issues_label, name: "UI")
    first = build_stubbed(
      :issue, project:, number: 1, title: "First", labels: [bug]
    )
    second = build_stubbed(
      :issue, project:, number: 2, title: "Second", labels: [bug, ui]
    )
    component = described_class.new(project:, issues: [first, second])

    render_inline(component)

    lists = page.all("[data-role=issue] ul[aria-label='Labels']")
    expect(lists.size).to eq(2)
    expect(lists.map { |list| list.all("li").map { it.text.squish } }).to eq(
      [%w[Bug], %w[Bug UI]]
    )
    card = page.find("[data-issue-id='#{second.id}']")
    expect(card.text.squish).to eq("P1-2 Second Bug UI")
    expect(card).to have_css("li span.bg-surface-strong.text-xs", count: 2)
    expect(card).to have_css("ul.gap-1.mt-2")
  end

  it "renders no list or spacing for an unlabelled card beside a tagged one" do
    project = build_stubbed(:issues_project, key: "P1")
    plain = build_stubbed(
      :issue, project:, number: 1, title: "Plain", labels: []
    )
    tagged = build_stubbed(
      :issue, project:, number: 2, title: "Tagged",
      labels: [build_stubbed(:issues_label, name: "Bug")]
    )
    component = described_class.new(project:, issues: [plain, tagged])

    render_inline(component)

    expect(page).to have_css("ul[aria-label='Labels']", count: 1)
    expect(page.find("[data-issue-id='#{tagged.id}']")).to have_css(
      "ul[aria-label='Labels'] li", text: "Bug"
    )
    unlabelled = page.find("[data-issue-id='#{plain.id}']")
    expect(unlabelled).not_to have_css("ul")
    expect(unlabelled).not_to have_css(".mt-2")
    expect(unlabelled.text.squish).to eq("P1-1 Plain")
  end

  it "shows every Label of a card with no count" do
    project = build_stubbed(:issues_project, key: "P1")
    labels = Array.new(9) { |i| build_stubbed(:issues_label, name: "L#{i}") }
    issue = build_stubbed(:issue, project:, title: "Many", labels:)
    component = described_class.new(project:, issues: [issue])

    render_inline(component)

    expect(page).to have_css("ul[aria-label='Labels'] li", count: 9)
    expect(page.all("li").map { it.text.squish }).to eq(labels.map(&:name))
    expect(page).not_to have_content("+")
  end

  it "keeps a long Label name whole and escapes Label markup" do
    project = build_stubbed(:issues_project, key: "P1")
    long = "Supercalifragilisticexpialidocious" * 2
    labels = [
      build_stubbed(:issues_label, name: long),
      build_stubbed(:issues_label, name: "<b>&")
    ]
    issue = build_stubbed(:issue, project:, title: "Odd", labels:)
    component = described_class.new(project:, issues: [issue])

    render_inline(component)

    card = page.find("[data-role=issue]")
    expect(card).to have_css("li span.truncate", text: long)
    expect(card).to have_css("li", text: "<b>&")
    expect(card).not_to have_css("b")
  end

  it "adds no link, button or focus target inside a labelled card" do
    project = build_stubbed(:issues_project, key: "P1")
    labels = [build_stubbed(:issues_label, name: "Bug")]
    issue = build_stubbed(:issue, project:, title: "Tagged", labels:)
    component = described_class.new(project:, issues: [issue])

    render_inline(component)

    card = page.find("[data-role=issue]")
    expect(card).to have_css("ul li", text: "Bug")
    expect(card).not_to have_css("a, button, [tabindex]")
    expect(page).to have_css("a[data-role=issue]", count: 1)
  end

  it "binds the Stimulus controller and the move keys" do
    component = described_class.new(
      project: build_stubbed(:issues_project), issues: []
    )

    render_inline(component)

    root = page.find("[data-controller~='issue-board']")
    expect(root["data-controller"].split).to eq(%w[issue-board card-panel])
    expect(root["data-action"].split).to eq(
      %w[
        keydown@window->issue-board#navigate
        keydown@window->card-panel#key
        mouseover->card-panel#track
        mouseout->card-panel#untrack
        issue-board:drag-start->card-panel#closeAll
      ]
    )
  end

  it "fills the height and scrolls each list on its own" do
    component = described_class.new(
      project: build_stubbed(:issues_project), issues: []
    )

    render_inline(component)

    root = page.find("[data-controller~='issue-board']")
    expect(root[:class].split).to include(
      "flex", "flex-col", "flex-1", "min-h-100", "-mb-4", "overflow-x-auto"
    )
    expect(root.find("> div")[:class].split).to include(
      "flex-1", "min-h-0"
    )
    column = page.first("[data-role=board-column]")
    row = column.find("h2").find(:xpath, "..")
    expect(row[:class].split).to include("flex", "items-center", "px-4", "pt-3")
    list = column.find("[data-issue-board-target=column]")
    scroller = list.find(:xpath, "..")
    expect(scroller[:class].split).to include(
      "flex-1", "min-h-0", "overflow-y-auto", "scroll-py-2"
    )
    expect(list[:class].split).to include(
      "flex-none", "min-h-full", "px-2", "pt-1", "pb-4", "gap-2"
    )
    expect(list[:class].split).not_to include("overflow-y-auto", "min-h-24")
  end

  it "renders a loader after the list of a column that has a cursor" do
    project = build_stubbed(:issues_project)
    issue = build_stubbed(
      :issue, project:, number: 1, status: :done, labels: []
    )
    component = described_class.new(
      project:, issues: [issue], cursors: {"done" => issue.position}
    )

    render_inline(component)

    list = page.find("[data-status=done]")
    scroller = list.find(:xpath, "..")
    frame_id = Issues::BoardColumnLoaderComponent.frame_id(project, "done")
    loader = scroller.find("turbo-frame##{frame_id}", visible: :all)
    expect(loader["src"]).to eq(
      project_board_column_path(project, "done", after: issue.position)
    )
    expect(list).not_to have_css("turbo-frame", visible: :all)
    expect(scroller.native.element_children.map(&:name)).to eq(
      %w[div turbo-frame]
    )
    expect(page).to have_css("turbo-frame", count: 1, visible: :all)
  end

  it "renders no loader for a column without a cursor" do
    project = build_stubbed(:issues_project)
    issue = build_stubbed(
      :issue, project:, number: 1, status: :done, labels: []
    )
    component = described_class.new(project:, issues: [issue])

    render_inline(component)

    expect(page).to have_css("[data-role=issue]", count: 1)
    expect(page).not_to have_css("turbo-frame", visible: :all)
  end

  it "leaves no whitespace between a list's tags and its Cards" do
    project = build_stubbed(:issues_project)
    issue = build_stubbed(
      :issue, project:, number: 1, status: :done, labels: []
    )
    component = described_class.new(project:, issues: [issue])

    render_inline(component)

    done = page.find("[data-status=done]")
    ready = page.find("[data-status=ready]")
    expect(done.native.children.first.name).to eq("a")
    expect(done.native.children.last.name).to eq("a")
    expect(ready.native.children.size).to eq(0)
  end

  it "shows no Issue count in a column header" do
    project = build_stubbed(:issues_project)
    issues = build_stubbed_list(
      :issue, 3, project:, status: :done, labels: []
    )
    component = described_class.new(project:, issues:)

    render_inline(component)

    headings = page.all("[data-role=board-column] h2")
    expect(headings.map { it.text.squish }).to eq(
      ["Backlog", "Ready", "In Progress", "In Review", "Done", "Cancelled"]
    )
  end

  it "counts the Sub-issues it is given, loaded or not" do
    project = build_stubbed(:issues_project, key: "P1")
    parent = build_stubbed(:issue, project:, number: 1, labels: [])
    unloaded = build_stubbed_list(
      :issue, 3, project:, labels: [], parent_id: parent.id, status: :done
    )
    component = described_class.new(
      project:, issues: [parent], sub_issues: {parent.id => unloaded}
    )

    render_inline(component)

    card = page.find("##{Issues::IssueCardComponent.target_id(parent)}")
    expect(card).to have_css(
      "[data-role=sub-issues-text]",
      text: ", 3 of 3 Sub-issues closed", visible: :all
    )
  end

  def blocked_board(count: 1, labels: [], status: :backlog)
    project = build_stubbed(:issues_project, key: "P1")
    issue = build_stubbed(
      :issue, project:, number: 1, title: "Blocked", status:, labels:
    )
    blockers = Array.new(count) do |i|
      build_stubbed(:issue, project:, number: i + 2, title: "Blocker #{i}")
    end
    [issue, blockers]
  end

  it "marks a Blocked Card once, before its identifier, whatever the " \
    "number of blockers" do
    issue, blockers = blocked_board(count: 3)
    plain = build_stubbed(
      :issue, project: issue.project, number: 9, title: "Plain", labels: []
    )
    component = described_class.new(
      project: issue.project,
      issues: [issue, plain], blockers: {issue.id => blockers}
    )

    render_inline(component)

    expect(page).to have_css("[data-role=blocked-indicator]", count: 1)
    card = page.find("[data-issue-id='#{issue.id}']")
    expect(card).to have_css("[data-role=blocked-indicator] svg", count: 1)
    html = card.native.to_html
    expect(html.index("blocked-indicator")).to be < html.index(">P1-1<")
    unmarked = page.find("[data-issue-id='#{plain.id}']")
    expect(unmarked).not_to have_css("[data-role=blocked-indicator], svg")
  end

  it "marks a Blocked Card in each open status" do
    %i[backlog ready in_progress in_review].each do |status|
      issue, blockers = blocked_board(status:)
      component = described_class.new(
        project: issue.project,
        issues: [issue], blockers: {issue.id => blockers}
      )

      render_inline(component)

      expect(page).to have_css(
        "[data-status=#{status}] [data-role=blocked-indicator]", count: 1
      )
    end
  end

  it "adds the blocker count after the title and before the Labels" do
    issue, blockers = blocked_board(
      count: 3, labels: [build_stubbed(:issues_label, name: "Bug")]
    )
    single, one = blocked_board(count: 1)
    one_board = described_class.new(
      project: single.project, issues: [single], blockers: {single.id => one}
    )
    board = described_class.new(
      project: issue.project, issues: [issue], blockers: {issue.id => blockers}
    )

    render_inline(board)

    card = page.find("[data-role=issue]")
    hidden = card.find("[data-role=blocked-text]")
    expect(hidden.text).to eq(", blocked by 3 open Issues")
    expect(card.text.squish).to eq(
      "P1-1 Blocked, blocked by 3 open Issues Bug"
    )
    expect(card.native.to_html).to include(
      "Blocked<span data-role=\"blocked-text\""
    )
    render_inline(one_board)
    expect(page.find("[data-role=blocked-text]").text)
      .to eq(", blocked by 1 open Issue")
  end

  it "leaves an unblocked Card's text as its identifier and title" do
    issue, = blocked_board
    component = described_class.new(
      project: issue.project, issues: [issue]
    )

    render_inline(component)

    card = page.find("[data-role=issue]")
    expect(card.text.squish).to eq("P1-1 Blocked")
    expect(card).not_to have_css("[data-role=blocked-text]")
  end

  it "renders one panel per Blocked Card after the columns, outside Cards" do
    issue, blockers = blocked_board(count: 2)
    plain = build_stubbed(
      :issue, project: issue.project, number: 9, title: "Plain", labels: []
    )
    component = described_class.new(
      project: issue.project,
      issues: [issue, plain], blockers: {issue.id => blockers}
    )

    render_inline(component)

    panels = page.all("[data-role=blockers-panel]", visible: :all)
    expect(panels.map { it["id"] }).to eq(["blockers_issue_#{issue.id}"])
    expect(panels.first.all("li", visible: :all).size).to eq(2)
    root = page.find("[data-controller~='issue-board']")
    expect(root).to have_css("> [data-role=blockers-panel]", visible: :all)
    expect(page).not_to have_css(
      "[data-role=issue] [data-role=blockers-panel]", visible: :all
    )
    expect(page).not_to have_css("a [data-role=blockers-panel]", visible: :all)
  end

  it "renders no panel for blockers of an Issue that is not on the Board" do
    issue, blockers = blocked_board
    component = described_class.new(
      project: issue.project,
      issues: [issue], blockers: {issue.id => blockers, 0 => blockers}
    )

    render_inline(component)

    expect(page).to have_css("[data-role=blocked-indicator]", count: 1)
    expect(page).to have_css(
      "[data-role=blockers-panel]", count: 1, visible: :all
    )
  end

  it "adds no link, button or focus target inside a Blocked Card" do
    issue, blockers = blocked_board(
      count: 2, labels: [build_stubbed(:issues_label, name: "Bug")]
    )
    component = described_class.new(
      project: issue.project, issues: [issue], blockers: {issue.id => blockers}
    )

    render_inline(component)

    card = page.find("[data-role=issue]")
    expect(card).to have_css("[data-role=blocked-indicator] svg")
    expect(card).to have_css("ul li", text: "Bug")
    expect(card).not_to have_css("a, button, [tabindex]")
    expect(page).to have_css("a[data-role=issue]", count: 1)
  end

  it "carries the failure message for the client" do
    component = described_class.new(
      project: build_stubbed(:issues_project), issues: []
    )

    render_inline(component)

    root = page.find("[data-controller~=issue-board]")
    expect(root["data-issue-board-failure-message-value"]).to eq(
      "Could not move the Issue."
    )
  end

  it "gives each status list an id from its status and Project" do
    project = build_stubbed(:issues_project)
    component = described_class.new(project:, issues: [])

    render_inline(component)

    lists = page.all("[data-issue-board-target=column]")
    expected = Issue.statuses.keys.map { "#{it}_column_project_#{project.id}" }
    expect(lists.map { it[:id] }).to eq(expected)
    expect(expected).to include(
      "in_progress_column_project_#{project.id}",
      "in_review_column_project_#{project.id}"
    )
    expect(expected).to eq(
      Issue.statuses.keys.map { described_class.column_id(project, it) }
    )
  end

  it "gives the same status a different list id on another Project" do
    first = build_stubbed(:issues_project)
    second = build_stubbed(:issues_project)

    render_inline(described_class.new(project: first, issues: []))
    first_id = page.find("[data-status=ready]")[:id]
    render_inline(described_class.new(project: second, issues: []))
    second_id = page.find("[data-status=ready]")[:id]

    expect(first_id).to eq("ready_column_project_#{first.id}")
    expect(second_id).to eq("ready_column_project_#{second.id}")
  end

  it "gives each card its own id and repeats no id" do
    project = build_stubbed(:issues_project, key: "P1")
    first = build_stubbed(:issue, project:, number: 1, labels: [])
    second = build_stubbed(
      :issue, project:, number: 2, status: :done, labels: []
    )

    render_inline(described_class.new(project:, issues: [first, second]))

    cards = page.all("[data-role=issue]")
    expect(cards.map { it[:id] }).to eq(
      ["card_issue_#{first.id}", "card_issue_#{second.id}"]
    )
    ids = page.all("[id]").map { it[:id] }
    expect(ids).to eq(ids.uniq)
    expect(ids.size).to be > 2
  end

  it "gives the Board root the id that target_id names" do
    project = build_stubbed(:issues_project)

    render_inline(described_class.new(project:, issues: []))

    expect(described_class.target_id(project))
      .to eq("board_project_#{project.id}")
    expect(page).to have_css(
      "##{described_class.target_id(project)}[data-controller~=issue-board]"
    )
  end

  it "gives each Parent its ring, text and panel from the Board's Issues" do
    project = build_stubbed(:issues_project, key: "P1")
    parent = build_stubbed(:issue, project:, number: 1, labels: [])
    done = build_stubbed(
      :issue, project:, number: 2, labels: [], parent_id: parent.id,
      status: :done
    )
    open = build_stubbed(
      :issue, project:, number: 3, labels: [], parent_id: parent.id
    )
    lone = build_stubbed(:issue, project:, number: 4, labels: [])
    component = described_class.new(
      project:, issues: [parent, done, open, lone],
      sub_issues: {parent.id => [done, open]}
    )

    render_inline(component)

    card = page.find("##{Issues::IssueCardComponent.target_id(parent)}")
    expect(card).to have_css("[data-role=sub-issue-progress]")
    expect(card).to have_css(
      "[data-role=sub-issues-text]",
      text: ", 1 of 2 Sub-issues closed", visible: :all
    )
    expect(page).to have_css("[data-role=sub-issue-progress]", count: 1)
    panels = page.all("[data-role=sub-issues-panel]", visible: :all)
    expect(panels.map { it["id"] }).to eq(
      [Issues::SubIssuesPanelComponent.panel_id(parent)]
    )
    expect(panels.first.all("li", visible: :all).size).to eq(2)
    root = page.find("[data-controller~='issue-board']")
    expect(root).to have_css("> [data-role=sub-issues-panel]", visible: :all)
    expect(page).not_to have_css(
      "[data-role=issue] [data-role=sub-issues-panel]", visible: :all
    )
  end

  it "counts only direct Sub-issues for a Parent that is itself a " \
    "Sub-issue" do
    project = build_stubbed(:issues_project, key: "P1")
    grandparent = build_stubbed(:issue, project:, number: 1, labels: [])
    child = build_stubbed(
      :issue, project:, number: 2, labels: [], parent_id: grandparent.id
    )
    grandchild = build_stubbed(
      :issue, project:, number: 3, labels: [], parent_id: child.id,
      status: :done
    )
    component = described_class.new(
      project:, issues: [grandparent, child, grandchild],
      sub_issues: {grandparent.id => [child], child.id => [grandchild]}
    )

    render_inline(component)

    top = page.find("##{Issues::IssueCardComponent.target_id(grandparent)}")
    middle = page.find("##{Issues::IssueCardComponent.target_id(child)}")
    expect(top).to have_css(
      "[data-role=sub-issues-text]",
      text: ", 0 of 1 Sub-issues closed", visible: :all
    )
    expect(middle).to have_css(
      "[data-role=sub-issues-text]",
      text: ", 1 of 1 Sub-issues closed", visible: :all
    )
  end
end

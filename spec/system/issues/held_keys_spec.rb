require "rails_helper"

RSpec.describe "Issue shortcuts with a held key", :js, type: :system do
  def keyboard = playwright.keyboard

  def issue_page
    issue = create(:issue, project_key: "INFRA")
    login_as(issue.user)
    visit(issue_path(issue))
    wait_for_stimulus("keyboard-shortcuts")
    issue
  end

  def board_page(statuses: [:ready])
    user = create(:user)
    project = create(:issues_project, user:, key: "SP")
    statuses.each { create(:issue, user:, project:, status: it) }
    login_as(user)
    visit(project_path(project))
    wait_for_stimulus("keyboard-shortcuts")
    wait_for_stimulus("issue-board")
    project
  end

  def expect_flashes(count)
    expect(page).to have_css("[data-role=flash]", count:)
  end

  def record_visits
    page.execute_script(<<~JS)
      window.__visits = []
      document.addEventListener("turbo:before-visit", (event) => {
        window.__visits.push(event.detail.url)
      })
    JS
  end

  def visits = page.evaluate_script("window.__visits")

  def record_key_repeats
    page.execute_script(<<~JS)
      window.__keydowns = []
      window.addEventListener("keydown", (event) => {
        window.__keydowns.push(
          {code: event.code, repeat: event.repeat,
           prevented: event.defaultPrevented}
        )
      })
    JS
  end

  def visible_status_count
    page.evaluate_script(<<~JS)
      [...document.querySelectorAll(
        "[popover]:popover-open [data-status-menu-target=option]"
      )].filter((option) => !option.hidden).length
    JS
  end

  def status_menu_open?
    page.evaluate_script(
      "!!document.querySelector('[data-controller=status-menu]:popover-open')"
    )
  end

  def focused_id = page.evaluate_script("document.activeElement.id")

  def active_text
    page.evaluate_script("document.activeElement.textContent").squish
  end

  def hold_and_expect_new_focus(*modifiers, key, downs:)
    modifiers.each { keyboard.down(it) }
    seen = []
    downs.times do
      keyboard.down(key)
      current = yield
      expect(seen).not_to include(current)
      seen << current
    end
    keyboard.up(key)
    modifiers.reverse_each { keyboard.up(it) }
  end

  def dialog_value(label)
    page.evaluate_script(
      "document.querySelector(\"dialog[open][aria-label='#{label}'] input\")" \
      "?.value"
    )
  end

  it "copies once for each held copy chord on the Issue page" do
    issue = issue_page
    grant_clipboard
    expect(page).to have_css("[data-role=flash-stack]", visible: :all)
    record_clipboard_writes

    hold("Meta", "Period", downs: 3)
    expect(clipboard_writes).to eq([issue.identifier])
    expect_flashes(1)
    expect(clipboard).to eq(issue.identifier)

    hold("Control", "Period", downs: 3)
    expect(clipboard_writes).to eq([issue.identifier] * 2)
    expect_flashes(2)

    hold("Meta", "Shift", "Period", downs: 3)
    expect(clipboard_writes.size).to eq(3)
    expect_flashes(3)
    expect(clipboard).to eq(issue.branch_name)

    hold("Control", "Shift", "Period", downs: 3)
    expect(clipboard_writes.last(2)).to eq([issue.branch_name] * 2)
    expect(clipboard_writes.size).to eq(4)
    expect_flashes(4)
  end

  it "copies again for each separate press of a copy chord" do
    issue_page
    grant_clipboard

    keyboard.press("Meta+Period")
    keyboard.press("Meta+Period")
    expect_flashes(2)

    keyboard.down("Meta")
    keyboard.down("Period")
    keyboard.up("Period")
    keyboard.down("Period")
    keyboard.up("Period")
    keyboard.up("Meta")
    expect_flashes(4)
  end

  it "copies the Focused Card once for a held copy chord on the Board" do
    project = board_page
    issue = project.issues.first
    grant_clipboard
    keyboard.press("j")
    expect(focused_id).to eq(Issues::IssueCardComponent.target_id(issue))

    record_clipboard_writes

    hold("Meta", "Period", downs: 3)
    expect(clipboard_writes).to eq([issue.identifier])
    expect_flashes(1)
    expect(clipboard).to eq(issue.identifier)

    hold("Meta", "Shift", "Period", downs: 3)
    expect(clipboard_writes).to eq([issue.identifier, issue.branch_name])
    expect_flashes(2)
    expect(clipboard).to eq(issue.branch_name)
  end

  it "starts one visit and keeps the title empty for a held C" do
    issue = issue_page
    record_visits

    4.times { keyboard.down("c") }
    expect(page).to have_current_path(new_project_issue_path(issue.project))
    expect(visits.size).to eq(1)
    wait_for_stimulus("keyboard-shortcuts")
    expect(page).to have_field("Title", focused: true)

    3.times { keyboard.down("c") }
    keyboard.up("c")
    expect(page).to have_field("Title", focused: true, with: "")
  end

  it "does not fire C on a repeat of a C that fired nothing" do
    issue = issue_page
    record_visits
    page.execute_script(<<~JS)
      document.body.insertAdjacentHTML("beforeend", "<input id=probe>")
      document.getElementById("probe").focus()
    JS

    keyboard.down("c")
    expect(page).to have_field("probe", with: "c")
    page.execute_script("document.getElementById('probe').blur()")
    keyboard.down("c")
    keyboard.up("c")
    expect(visits).to eq([])

    keyboard.press("c")
    expect(page).to have_current_path(new_project_issue_path(issue.project))
    expect(visits.size).to eq(1)
  end

  it "opens the Status menu with a held S and leaves its filter empty" do
    issue_page

    hold("s", downs: 4)
    expect(page).to have_field("Filter statuses", with: "")
    expect(status_menu_open?).to be(true)
    expect(visible_status_count).to eq(6)
    keyboard.press("Escape")
    expect(status_menu_open?).to be(false)

    hold("s", downs: 3)
    expect(page).to have_field("Filter statuses", with: "")
    expect(status_menu_open?).to be(true)
    expect(visible_status_count).to eq(6)
  end

  it "goes to the lists after a held G and then I or P" do
    issue = issue_page
    project = issue.project

    hold("g", downs: 2)
    keyboard.press("i")
    expect(page).to have_current_path(project_path(project))

    visit(issue_path(issue))
    wait_for_stimulus("keyboard-shortcuts")
    hold("g", downs: 3)
    keyboard.press("i")
    expect(page).to have_current_path(project_path(project))

    visit(issue_path(issue))
    wait_for_stimulus("keyboard-shortcuts")
    hold("g", downs: 2)
    keyboard.press("p")
    expect(page).to have_current_path(projects_path)
  end

  it "opens Open an Issue after a held O and keeps its field empty" do
    issue_page

    hold("o", downs: 2)
    keyboard.press("i")
    expect(page).to have_css("dialog[open][aria-label='Open an Issue']")
    keyboard.press("Escape")
    expect(page).to have_no_css("dialog[open]")

    keyboard.press("o")
    hold("i", downs: 3)

    expect(page).to have_css("dialog[open][aria-label='Open an Issue']")
    expect(dialog_value("Open an Issue")).to eq("")
  end

  it "does not extend a G sequence with the repeats of a held G" do
    issue = issue_page
    playwright.clock.install
    playwright.clock.pause_at(Time.now + 60)
    record_visits

    keyboard.down("g")
    playwright.clock.run_for(600)
    keyboard.down("g")
    playwright.clock.run_for(600)
    keyboard.down("g")
    keyboard.up("g")
    keyboard.press("i")
    playwright.clock.run_for(100)
    keyboard.press("c")

    expect(visits.map { URI(it).path })
      .to eq([new_project_issue_path(issue.project)])
  end

  it "keeps moving through the Board with a held J, K, L and H" do
    project = board_page(
      statuses: [:ready] * 4 + [:in_progress, :in_review, :done]
    )
    cards = project.issues.map { Issues::IssueCardComponent.target_id(it) }

    hold_and_expect_new_focus("j", downs: 4) { focused_id }
    expect(cards).to include(focused_id)
    hold_and_expect_new_focus("k", downs: 3) { focused_id }
    hold_and_expect_new_focus("l", downs: 3) { focused_id }
    hold_and_expect_new_focus("h", downs: 3) { focused_id }
  end

  it "keeps moving through the Project list with a held J" do
    user = create(:user)
    3.times { |i| create(:issues_project, user:, key: "P#{i}") }
    login_as(user)
    visit(projects_path)
    wait_for_stimulus("project-list")

    hold_and_expect_new_focus("j", downs: 3) { active_text }
  end

  it "keeps moving through a card panel's rows with a held J" do
    user = create(:user)
    project = create(:issues_project, user:, key: "K")
    blocked = create(:issue, user:, project:, title: "Waits")
    4.times do |i|
      blocker = create(
        :issue, user:, project:, title: "Blocker #{i}", status: :ready
      )
      create(:issues_link, source_issue: blocker, target_issue: blocked)
    end
    login_as(user)
    visit(project_path(project))
    wait_for_stimulus("card-panel")
    keyboard.press("j")
    keyboard.press("b")
    expect(page).to have_css("[data-role=blockers-panel]:popover-open")

    hold_and_expect_new_focus("j", downs: 3) { active_text }
  end

  it "keeps the browser default of a held key that fired no shortcut" do
    issue_page
    record_key_repeats

    hold("ArrowDown", downs: 3)

    log = page.evaluate_script("window.__keydowns")
    expect(log.map { it["repeat"] }).to eq([false, true, true])
    expect(log.map { it["prevented"] }).to eq([false, false, false])
  end

  it "types a held key in the Status menu filter after the user lets go" do
    issue_page

    keyboard.press("s")
    expect(page).to have_field("Filter statuses", focused: true, with: "")
    hold("s", downs: 3)

    expect(page).to have_field("Filter statuses", with: "sss")
  end

  it "moves through the Status menu with a held Ctrl N" do
    issue_page
    keyboard.press("s")
    expect(page).to have_field("Filter statuses", focused: true)

    hold_and_expect_new_focus("Control", "n", downs: 3) do
      page.evaluate_script("document.activeElement.dataset.label")
    end
  end
end

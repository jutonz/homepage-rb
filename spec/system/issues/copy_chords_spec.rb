require "rails_helper"

RSpec.describe "Issue copy chords", :js, type: :system do
  def issue_page(key: "INFRA")
    user = create(:user)
    project = create(:issues_project, user:, key:)
    issue = create(:issue, user:, project:)
    login_as(user)
    visit(issue_path(issue))
    wait_for_stimulus("keyboard-shortcuts")
    issue
  end

  def grant_clipboard
    playwright.context.grant_permissions(
      ["clipboard-read", "clipboard-write"]
    )
  end

  def clipboard
    playwright.evaluate("() => navigator.clipboard.readText()")
  end

  def overwrite_clipboard(text)
    playwright.evaluate(
      "(text) => navigator.clipboard.writeText(text)", arg: text
    )
  end

  def reject_clipboard_writes
    page.execute_script(<<~JS)
      navigator.clipboard.writeText = () =>
        Promise.reject(new DOMException("no", "NotAllowedError"))
    JS
  end

  def remove_clipboard
    page.execute_script(
      "Object.defineProperty(navigator, 'clipboard', {value: undefined})"
    )
  end

  def record_keydowns
    page.execute_script(<<~JS)
      window.__prevented = []
      window.addEventListener("keydown", (event) => {
        if (event.code !== "Period") return
        window.__prevented.push(event.defaultPrevented)
      })
    JS
  end

  def record_visits
    page.execute_script(<<~JS)
      window.__visits = []
      document.addEventListener("turbo:before-visit", (event) => {
        window.__visits.push(event.detail.url)
        event.preventDefault()
      })
    JS
  end

  def prevented
    page.evaluate_script("window.__prevented")
  end

  def dispatch_chord(init)
    page.execute_script(<<~JS)
      document.activeElement.dispatchEvent(new KeyboardEvent("keydown",
        Object.assign({bubbles: true, cancelable: true}, #{init.to_json})))
    JS
  end

  def expect_toast(text, region:, total: 1)
    expect(page).to have_css("[data-role=flash]", count: total)
    newest = page.all("[role=#{region}] [data-role=flash]").last
    expect(newest.text).to eq(text)
  end

  def expect_no_toast
    expect(page).to have_no_css("[data-role=flash]")
  end

  def clipboard_becomes?(text)
    playwright.evaluate(<<~JS, arg: text)
      async (text) => {
        for (let i = 0; i < 50; i++) {
          if (await navigator.clipboard.readText() === text) return true
          await new Promise((resolve) => setTimeout(resolve, 50))
        }
        return false
      }
    JS
  end

  def board(key: "SP")
    user = create(:user)
    project = create(:issues_project, :copy_board, user:, key:)
    login_as(user)
    visit(project_path(project))
    wait_for_stimulus("keyboard-shortcuts")
    wait_for_stimulus("issue-board")
    [project, project.issues.order(:number).to_a]
  end

  def focused_issue(issues)
    id = page.evaluate_script("document.activeElement.id")
    issues.find { Issues::IssueCardComponent.target_id(it) == id }
  end

  def focus_card(issue)
    id = Issues::IssueCardComponent.target_id(issue)
    page.execute_script("document.getElementById(#{id.to_json}).focus()")
  end

  def press(chord) = playwright.keyboard.press(chord)

  it "copies the identifier and the branch name with each chord" do
    issue = issue_page
    grant_clipboard
    record_keydowns
    expect(page).to have_css("[data-role=flash-stack]", visible: :all)
    expect(page).to have_no_css("[data-role=flash]")
    page.execute_script("document.querySelector('main a, a').focus()")

    press("Meta+Period")
    expect_toast("Copied #{issue.identifier}", region: "status", total: 1)
    expect(clipboard).to eq(issue.identifier)

    press("Meta+Shift+Period")
    expect_toast("Copied #{issue.branch_name}", region: "status", total: 2)
    expect(clipboard).to eq(issue.branch_name)

    press("Control+Period")
    expect_toast("Copied #{issue.identifier}", region: "status", total: 3)
    overwrite_clipboard("stale")
    press("Control+Shift+Period")
    expect_toast("Copied #{issue.branch_name}", region: "status", total: 4)
    expect(clipboard).to eq(issue.branch_name)

    press("Meta+Control+Period")
    expect_toast("Copied #{issue.identifier}", region: "status", total: 5)
    overwrite_clipboard("stale")
    press("Meta+Control+Shift+Period")
    expect_toast("Copied #{issue.branch_name}", region: "status", total: 6)
    expect(clipboard).to eq(issue.branch_name)

    overwrite_clipboard("stale")
    dispatch_chord(
      {key: ".", code: "Period", metaKey: true, shiftKey: true}
    )
    expect(clipboard_becomes?(issue.branch_name)).to be(true)
    expect_toast("Copied #{issue.branch_name}", region: "status", total: 7)
    overwrite_clipboard("stale")
    dispatch_chord(
      {key: ">", code: "Period", metaKey: true, shiftKey: true}
    )
    expect(clipboard_becomes?(issue.branch_name)).to be(true)
    expect(prevented).to all(be(true))
    expect(prevented.size).to be >= 8
  end

  it "copies an Issue identifier that HTML escapes, exactly" do
    issue = issue_page(key: %(A&"<b>))
    grant_clipboard

    press("Meta+Period")

    expect_toast("Copied #{issue.identifier}", region: "status")
    expect(clipboard).to eq(issue.identifier)
  end

  it "shows Copy failed and keeps the clipboard when the write fails" do
    issue = issue_page
    grant_clipboard
    overwrite_clipboard("old")
    reject_clipboard_writes

    press("Meta+Period")

    expect_toast("Copy failed", region: "alert")
    expect(page).to have_no_css("[role=status] [data-role=flash]")
    expect(clipboard).to eq("old")

    visit(issue_path(issue))
    wait_for_stimulus("keyboard-shortcuts")
    press("Meta+Period")
    expect_toast("Copied #{issue.identifier}", region: "status")
    reject_clipboard_writes
    press("Meta+Shift+Period")
    expect_toast("Copy failed", region: "alert", total: 2)
    expect(page).to have_css(
      "[role=status] [data-role=flash]",
      text: "Copied #{issue.identifier}", count: 1
    )

    visit(issue_path(issue))
    wait_for_stimulus("keyboard-shortcuts")
    remove_clipboard
    press("Meta+Period")
    expect_toast("Copy failed", region: "alert")
  end

  it "leaves both toasts after a success that follows a failure" do
    issue = issue_page
    grant_clipboard
    page.execute_script("window.__writeText = navigator.clipboard.writeText")
    reject_clipboard_writes
    press("Meta+Period")
    expect_toast("Copy failed", region: "alert")
    page.execute_script("navigator.clipboard.writeText = window.__writeText")

    press("Meta+Period")

    expect_toast("Copied #{issue.identifier}", region: "status", total: 2)
    expect(page).to have_css(
      "[role=alert] [data-flash-type=alert]", text: "Copy failed", count: 1
    )
    expect(clipboard).to eq(issue.identifier)
  end

  it "stacks each copy toast below the one before it" do
    issue = issue_page
    grant_clipboard

    press("Meta+Period")
    expect_toast("Copied #{issue.identifier}", region: "status")
    press("Meta+Shift+Period")
    expect_toast("Copied #{issue.branch_name}", region: "status", total: 2)
    press("Meta+Shift+Period")
    expect_toast("Copied #{issue.branch_name}", region: "status", total: 3)

    tops = flash_geometry
    expect(tops.map { it["text"] }).to eq(
      [
        "Copied #{issue.identifier}",
        "Copied #{issue.branch_name}",
        "Copied #{issue.branch_name}"
      ]
    )
    expect(tops.map { it["top"] }).to eq(tops.map { it["top"] }.sort)
    expect(tops.map { it["top"] }.uniq.size).to eq(3)
  end

  it "removes a notice toast at 5000 ms and an alert toast too" do
    issue = issue_page
    grant_clipboard
    playwright.clock.install
    playwright.clock.pause_at(Time.now + 60)

    press("Meta+Period")
    expect_toast("Copied #{issue.identifier}", region: "status")
    playwright.clock.run_for(4999)
    expect(page).to have_css("[data-role=flash]")
    playwright.clock.run_for(1)
    expect_no_toast

    reject_clipboard_writes
    press("Meta+Period")
    expect_toast("Copy failed", region: "alert")
    playwright.clock.run_for(4999)
    expect(page).to have_css("[data-role=flash]")
    playwright.clock.run_for(1)
    expect_no_toast
  end

  it "ignores Alt chords and a bare period, then copies a chord" do
    issue = issue_page
    grant_clipboard
    overwrite_clipboard("old")
    record_keydowns

    press("Meta+Alt+Period")
    press("Control+Alt+Period")
    press("Meta+Alt+Shift+Period")
    press("Period")
    press("Shift+Period")
    expect(prevented.size).to be >= 5
    expect(prevented).to all(be(false))
    expect_no_toast
    expect(clipboard).to eq("old")

    press("Meta+Period")

    expect_toast("Copied #{issue.identifier}", region: "status")
    expect(prevented.last).to be(true)
  end

  it "ignores the chords in text entry and during composition" do
    issue = issue_page
    grant_clipboard
    overwrite_clipboard("old")
    record_keydowns
    page.execute_script(<<~JS)
      const editable = document.createElement("div")
      editable.setAttribute("contenteditable", "true")
      editable.id = "editable"
      document.body.append(editable)
    JS
    targets = [
      "textarea", "[aria-label='Find an Issue to link']",
      "[aria-label='Link type']", "#editable"
    ]

    targets.each do |selector|
      page.execute_script(
        "document.querySelector(#{selector.to_json}).focus()"
      )
      press("Meta+Period")
      press("Control+Shift+Period")
    end
    page.execute_script("document.activeElement.blur()")
    dispatch_chord(
      {key: ".", code: "Period", metaKey: true, isComposing: true}
    )

    expect(prevented.size).to be >= 9
    expect(prevented).to all(be(false))
    expect_no_toast
    expect(clipboard).to eq("old")

    press("Meta+Period")
    expect_toast("Copied #{issue.identifier}", region: "status")
  end

  it "ignores the chords while a dialog is open" do
    issue = issue_page
    grant_clipboard
    overwrite_clipboard("old")

    press("Meta+KeyK")
    expect(page).to have_css("dialog[open]")
    press("Meta+Period")
    press("Meta+Shift+Period")
    press("Escape")
    press("Shift+Slash")
    expect(page).to have_css("dialog[open][aria-label='Keyboard shortcuts']")
    press("Meta+Period")
    press("Escape")
    press("o")
    press("i")
    expect(page).to have_css("dialog[open][aria-label='Open an Issue']")
    press("Control+Period")
    press("Escape")

    expect(page).to have_no_css("dialog[open]")
    expect_no_toast
    expect(clipboard).to eq("old")
    press("Meta+Period")
    expect_toast("Copied #{issue.identifier}", region: "status")
  end

  it "keeps a pending G or O sequence through a copy chord" do
    issue = issue_page
    grant_clipboard
    overwrite_clipboard("old")

    press("o")
    press("Meta+Shift+Period")
    expect_toast("Copied #{issue.branch_name}", region: "status")
    press("i")
    expect(page).to have_css("dialog[open][aria-label='Open an Issue']")
    press("Escape")

    press("g")
    press("Meta+Period")
    expect_toast("Copied #{issue.identifier}", region: "status", total: 2)
    press("i")
    expect(page).to have_current_path(project_path(issue.project))
  end

  it "does not restart the sequence timer on a copy chord" do
    issue = issue_page
    grant_clipboard
    playwright.clock.install
    playwright.clock.pause_at(Time.now + 60)
    record_visits

    press("g")
    playwright.clock.run_for(600)
    press("Meta+Period")
    expect_toast("Copied #{issue.identifier}", region: "status")
    playwright.clock.run_for(600)
    press("i")

    expect(page.evaluate_script("window.__visits")).to eq([])
  end

  it "copies the focused Card's identifier and Branch name on the Board" do
    _project, issues = board
    grant_clipboard
    record_keydowns

    press("j")
    focused = focused_issue(issues)
    press("Meta+Period")
    expect_toast("Copied #{focused.identifier}", region: "status")
    expect(clipboard).to eq(focused.identifier)
    press("Meta+Shift+Period")
    expect_toast("Copied #{focused.branch_name}", region: "status", total: 2)
    expect(clipboard).to eq(focused.branch_name)
    press("Control+Period")
    expect_toast("Copied #{focused.identifier}", region: "status", total: 3)
    overwrite_clipboard("stale")
    press("Control+Shift+Period")
    expect_toast("Copied #{focused.branch_name}", region: "status", total: 4)
    expect(clipboard).to eq(focused.branch_name)
    overwrite_clipboard("stale")
    dispatch_chord(
      {key: ">", code: "Period", metaKey: true, shiftKey: true}
    )
    expect(clipboard_becomes?(focused.branch_name)).to be(true)
    expect(prevented).to all(be(true))
    expect(prevented.size).to be >= 5

    %w[l j k h].each do |key|
      before = focused
      press(key)
      focused = focused_issue(issues)
      overwrite_clipboard("stale")
      press("Meta+Period")
      expect(clipboard_becomes?(focused.identifier)).to be(true)
      expect(focused).not_to eq(before)
    end
  end

  it "copies nothing on the Board until a Card has focus" do
    _project, issues = board
    grant_clipboard
    overwrite_clipboard("old")
    record_keydowns
    page.execute_script(<<~JS)
      window.__errors = []
      const original = console.error
      console.error = (...args) => {
        window.__errors.push(String(args[0]))
        original(...args)
      }
    JS

    press("Meta+Period")
    press("Meta+Shift+Period")
    page.execute_script(
      "document.querySelector('a[href*=\"issues/new\"]').focus()"
    )
    expect(page.evaluate_script("document.activeElement.tagName")).to eq("A")
    press("Meta+Period")
    press("Meta+Shift+Period")
    find("##{Issues::IssueCardComponent.target_id(issues.first)}").hover
    press("Meta+Period")
    press("Meta+Shift+Period")

    expect(prevented).to eq([false] * 6)
    expect_no_toast
    expect(clipboard).to eq("old")
    expect(page.evaluate_script("window.__errors")).to eq([])

    focus_card(issues.second)
    press("Meta+Period")

    expect_toast("Copied #{issues.second.identifier}", region: "status")
    expect(clipboard).to eq(issues.second.identifier)
  end

  it "copies exactly an identifier that HTML escapes on the Board" do
    _project, issues = board(key: %(A&"<b>))
    grant_clipboard

    focus_card(issues.first)
    press("Meta+Period")

    expect_toast("Copied #{issues.first.identifier}", region: "status")
    expect(clipboard).to eq(issues.first.identifier)
  end

  it "copies nothing from focus inside the Blockers panel or Sub-issues list" do
    _project, issues = board
    grant_clipboard
    overwrite_clipboard("old")
    record_keydowns
    focus_card(issues.first)

    press("b")
    expect(page).to have_css("[popover]:popover-open a:focus")
    press("Meta+Period")
    press("Meta+Shift+Period")
    press("Escape")
    focus_card(issues.first)
    press("u")
    expect(page).to have_css("[popover]:popover-open a:focus")
    press("Meta+Period")
    press("Escape")

    expect(prevented).to eq([false] * 3)
    expect_no_toast
    expect(clipboard).to eq("old")
    expect(focused_issue(issues)).to eq(issues.first)
    press("Meta+Period")
    expect_toast("Copied #{issues.first.identifier}", region: "status")
  end

  it "leaves both toasts on the Board after a success that follows a failure" do
    _project, issues = board
    grant_clipboard
    overwrite_clipboard("old")
    focus_card(issues.first)
    page.execute_script("window.__writeText = navigator.clipboard.writeText")
    reject_clipboard_writes

    press("Meta+Period")

    expect_toast("Copy failed", region: "alert")
    expect(clipboard).to eq("old")
    page.execute_script("navigator.clipboard.writeText = window.__writeText")
    press("Meta+Period")
    expect_toast(
      "Copied #{issues.first.identifier}", region: "status", total: 2
    )
    expect(page).to have_css(
      "[role=alert] [data-flash-type=alert]", text: "Copy failed", count: 1
    )
    press("Meta+Shift+Period")
    expect_toast(
      "Copied #{issues.first.branch_name}", region: "status", total: 3
    )
    remove_clipboard
    press("Meta+Period")
    expect_toast("Copy failed", region: "alert", total: 4)
    expect(page).to have_css("[role=status] [data-role=flash]", count: 2)
  end

  it "ignores the chords on the Board in text, dialogs, IME and Alt" do
    _project, issues = board
    grant_clipboard
    overwrite_clipboard("old")
    record_keydowns
    focus_card(issues.first)

    press("Meta+Alt+Period")
    press("Meta+KeyK")
    expect(page).to have_css("dialog[open] input:focus")
    press("Meta+Period")
    press("Escape")
    press("Shift+Slash")
    expect(page).to have_css("dialog[open][aria-label='Keyboard shortcuts']")
    press("Meta+Period")
    press("Escape")
    focus_card(issues.first)
    dispatch_chord(
      {key: ".", code: "Period", metaKey: true, isComposing: true}
    )

    expect(prevented).to eq([false] * 4)
    expect_no_toast
    expect(clipboard).to eq("old")
    press("Meta+Period")
    expect_toast("Copied #{issues.first.identifier}", region: "status")
  end

  it "keeps a pending G or O sequence through a copy chord on the Board" do
    _project, issues = board
    grant_clipboard
    focus_card(issues.first)
    record_visits

    press("g")
    press("Meta+Period")
    expect_toast("Copied #{issues.first.identifier}", region: "status")
    press("i")
    expect(page.evaluate_script("window.__visits")).to eq(
      [page.current_url.sub(/#.*/, "")]
    )
    press("o")
    press("Meta+Shift+Period")
    expect_toast(
      "Copied #{issues.first.branch_name}", region: "status", total: 2
    )
    press("i")

    expect(page).to have_css("dialog[open][aria-label='Open an Issue']")
  end

  it "copies the current identifier of a Card that a Live update re-rendered",
    :real_cable do
    project, issues = board
    grant_clipboard
    expect(page).to have_css("turbo-cable-stream-source[connected]")
    project.update!(key: "ZZ")
    issues.each { Issues::Broadcaster.issue_changed(it) }
    expect(page).to have_css("[data-role=issue]", text: "ZZ-", count: 4)

    press("j")
    focused = focused_issue(issues)
    press("Meta+Period")

    expect_toast("Copied ZZ-#{focused.number}", region: "status")
    expect(clipboard).to eq("ZZ-#{focused.number}")
  end

  it "copies nothing and leaves the default on pages with no Issue" do
    user = create(:user)
    issue = create(:issue, user:)
    project = issue.project
    label = create(:issues_label, user:)
    login_as(user)
    paths = [
      edit_issue_path(issue), new_project_issue_path(project),
      projects_path, labels_path, edit_label_path(label)
    ]
    grant_clipboard

    paths.each do |path|
      visit(path)
      wait_for_stimulus("keyboard-shortcuts")
      overwrite_clipboard("old")
      record_keydowns
      press("Meta+Period")
      press("Meta+Shift+Period")
      expect(prevented.size).to be >= 2
      expect(prevented).to all(be(false))
      expect_no_toast
      expect(clipboard).to eq("old")
    end

    visit(issue_path(issue))
    wait_for_stimulus("keyboard-shortcuts")
    press("Meta+Period")
    expect_toast("Copied #{issue.identifier}", region: "status")
  end
end

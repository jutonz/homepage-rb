require "rails_helper"

RSpec.describe "Ctrl N and P in menus and lists", type: :system do
  def open_issue_page(issue, *controllers)
    login_as(issue.user)
    visit(issue_path(issue))
    wait_for_stimulus("keyboard-shortcuts")
    controllers.each { wait_for_stimulus(it) }
  end

  def open_status_menu
    page.send_keys("s")
    expect(page).to have_field("Filter statuses", focused: true)
  end

  def active_status
    page.evaluate_script("document.activeElement.dataset.label")
  end

  def status_menu_open?
    page.evaluate_script(
      "!!document.querySelector('[data-controller=status-menu]:popover-open')"
    )
  end

  def palette_open?
    page.evaluate_script(
      "!!document.querySelector(" \
        "'dialog[aria-label=\"Command palette\"][open]')"
    )
  end

  def active_label
    page.evaluate_script(
      "document.activeElement.closest('[data-label]')?.dataset.label"
    )
  end

  def ctrl(key) = page.send_keys([:control, key])

  def open_board(issue)
    login_as(issue.user)
    visit(project_path(issue.project))
    wait_for_stimulus("card-panel")
    wait_for_stimulus("keyboard-shortcuts")
  end

  def focus_card(issue)
    page.execute_script(
      "document.querySelector(" \
        "\"[data-role=issue][data-issue-id='#{issue.id}']\").focus()"
    )
  end

  def expect_panel_focus(title)
    expect(page).to have_css(
      "[data-card-panel-target~=panel] a:focus", text: title
    )
  end

  def panel_open?
    page.evaluate_script(
      "!!document.querySelector(" \
        "'[data-card-panel-target~=panel]:popover-open')"
    )
  end

  it "moves through the Status menu with Ctrl N, P, J and K", :js do
    issue = create(:issue)
    open_issue_page(issue, "status-menu")
    open_status_menu
    record_keydowns

    press_ignored_combos("n")

    expect(page).to have_field("Filter statuses", focused: true)
    expect_ignored_keydowns("n")
    ctrl("n")
    expect(active_status).to eq("Backlog")
    expect(keydowns_for("n").last).to eq(["n", "ctrl", true])
    press_ignored_combos("p")
    expect(active_status).to eq("Backlog")
    expect_ignored_keydowns("p")
    ctrl("p")
    expect(active_status).to eq("Cancelled")
    expect(keydowns_for("p").last).to eq(["p", "ctrl", true])
    ctrl("n")
    expect(active_status).to eq("Backlog")
    ctrl("j")
    expect(active_status).to eq("Ready")
    ctrl("k")
    expect(active_status).to eq("Backlog")
    expect(page).to have_current_path(issue_path(issue))
    expect(status_menu_open?).to be(true)
    find_field("Filter statuses").click
    ctrl("p")
    expect(active_status).to eq("Cancelled")
    find_field("Filter statuses").click
    find_field("Filter statuses").fill_in(with: "in")
    expect(page).to have_css(
      "[data-status-menu-target=option]:not([hidden])", count: 2
    )
    ctrl("n")
    expect(active_status).to eq("In Progress")
    ctrl("n")
    expect(active_status).to eq("In Review")
    ctrl("n")
    expect(active_status).to eq("In Progress")
    ctrl("p")
    expect(active_status).to eq("In Review")
    find_field("Filter statuses").click
    find_field("Filter statuses").fill_in(with: "zzz")
    ctrl("n")
    ctrl("p")
    expect(page).to have_field("Filter statuses", focused: true)
    expect(status_menu_open?).to be(true)
    find_field("Filter statuses").fill_in(with: "")
    ctrl("n")
    expect(active_status).to eq("Backlog")
    page.send_keys(:down)
    expect(active_status).to eq("Ready")

    ctrl("k")

    expect(active_status).to eq("Backlog")
    expect(status_menu_open?).to be(true)
    expect(palette_open?).to be(false)
    page.send_keys([:meta, "k"])
    expect(page).to have_css("dialog[aria-label='Command palette'][open]")
  end

  it "ignores Ctrl, Alt and Meta with a digit in the Status menu", :js do
    issue = create(:issue)
    open_issue_page(issue, "status-menu")
    open_status_menu
    record_keydowns

    page.send_keys([:control, "2"], [:alt, "2"], [:meta, "2"])

    expect(keydowns_for("2").size).to eq(3)
    expect(status_menu_open?).to be(true)
    expect(page).to have_css(
      "button[aria-label='Change status']", text: "Backlog"
    )
    page.send_keys("2")
    expect(page).to have_css(
      "button[aria-label='Change status']", text: "Ready"
    )
  end

  it "moves through the Label menu with Ctrl N, P, J and K", :js do
    issue = create(:issue)
    %w[Bug Docs Doom Feature].each do |name|
      create(:issues_label, user: issue.user, name:)
    end
    open_issue_page(issue, "label-menu")
    click_button("Change labels")
    expect(page).to have_field("Filter labels", focused: true)
    record_keydowns

    press_ignored_combos("n")

    expect(page).to have_field("Filter labels", focused: true)
    expect_ignored_keydowns("n")
    ctrl("n")
    expect(active_label).to eq("Bug")
    expect(keydowns_for("n").last).to eq(["n", "ctrl", true])
    press_ignored_combos("p")
    expect(active_label).to eq("Bug")
    expect_ignored_keydowns("p")
    ctrl("p")
    expect(active_label).to eq("Feature")
    expect(keydowns_for("p").last).to eq(["p", "ctrl", true])
    ctrl("n")
    expect(active_label).to eq("Bug")
    ctrl("j")
    expect(active_label).to eq("Docs")
    ctrl("k")
    expect(active_label).to eq("Bug")
    ctrl("k")
    expect(active_label).to eq("Feature")
    expect(page).to have_current_path(issue_path(issue))
    find_field("Filter labels").click
    find_field("Filter labels").fill_in(with: "do")
    expect(page).to have_css(
      "[data-label-menu-target=option]:not([hidden])", count: 2
    )
    ctrl("n")
    expect(active_label).to eq("Docs")
    ctrl("n")
    expect(active_label).to eq("Doom")
    ctrl("n")
    expect(active_label).to eq("Docs")
    ctrl("p")
    expect(active_label).to eq("Doom")
  end

  it "moves through the Blockers panel with Ctrl N, P, J and K", :js do
    waits = create(:issue, :with_blockers)
    open_board(waits)
    focus_card(waits)
    page.send_keys("b")
    expect_panel_focus("Alpha")
    record_keydowns

    press_ignored_combos("n")

    expect_panel_focus("Alpha")
    expect_ignored_keydowns("n")
    ctrl("p")
    expect_panel_focus("Alpha")
    ctrl("n")
    expect_panel_focus("Beta")
    expect(keydowns_for("n").last).to eq(["n", "ctrl", true])
    ctrl("j")
    expect_panel_focus("Gamma")
    ctrl("n")
    expect_panel_focus("Gamma")
    ctrl("p")
    expect_panel_focus("Beta")
    expect(keydowns_for("p").last).to eq(["p", "ctrl", true])
    ctrl("k")
    expect_panel_focus("Alpha")
    expect(panel_open?).to be(true)
    expect(palette_open?).to be(false)
    expect(page).to have_current_path(project_path(waits.project))
    ctrl("n")
    expect_panel_focus("Beta")

    dispatch_ctrl_uppercase

    expect_panel_focus("Beta")
    expect(palette_open?).to be(false)
    page.send_keys([:meta, "k"])
    expect(page).to have_css("dialog[aria-label='Command palette'][open]")
  end

  it "moves through the Sub-issues list with Ctrl N, P, J and K", :js do
    parent = create(:issue, :with_sub_issues)
    open_board(parent)
    focus_card(parent)
    page.send_keys("u")
    expect_panel_focus("First")

    ctrl("n")
    expect_panel_focus("Second")
    ctrl("j")
    expect_panel_focus("Third")
    ctrl("n")
    expect_panel_focus("Third")
    ctrl("p")
    expect_panel_focus("Second")
    ctrl("k")
    expect_panel_focus("First")
    ctrl("p")
    expect_panel_focus("First")
    expect(palette_open?).to be(false)
  end

  it "opens the palette with Ctrl K and Cmd K outside the menus", :js do
    issue = create(:issue)
    create(:issues_comment, issue:)
    open_issue_page(issue)

    page.send_keys([:control, "k"])
    expect(page).to have_css("dialog[aria-label='Command palette'][open]")
    page.send_keys(:escape)
    expect(page).to have_no_css("dialog[open]")
    page.send_keys([:meta, "k"])
    expect(page).to have_css("dialog[aria-label='Command palette'][open]")
    page.send_keys(:escape)
    expect(page).to have_no_css("dialog[open]")
    page.execute_script(
      "document.querySelector('[aria-label=\"Comment actions\"]').click()"
    )
    expect(page).to have_css("[popover]:popover-open")
    page.execute_script(
      "document.querySelector('[aria-label=\"Edit comment\"]').focus()"
    )

    page.send_keys([:control, "k"])

    expect(page).to have_css("dialog[aria-label='Command palette'][open]")
  end
end

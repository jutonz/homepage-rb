require "rails_helper"

RSpec.describe "Issue Status menu", type: :system do
  def open_page(issue)
    login_as(issue.user)
    visit(issue_path(issue))
    wait_for_stimulus("status-menu")
    wait_for_stimulus("keyboard-shortcuts")
  end

  def open_menu
    click_button("Change status")
    expect(page).to have_field("Filter statuses", focused: true)
  end

  def open_with_s
    page.send_keys("s")
    expect(page).to have_field("Filter statuses", focused: true)
  end

  def menu_open?
    page.evaluate_script(
      "!!document.querySelector('[data-controller=status-menu]:popover-open')"
    )
  end

  def labels
    page.all("[data-status-menu-target=option]", visible: :visible)
      .map { it["data-label"] }
  end

  def active_label
    page.evaluate_script("document.activeElement.dataset.label")
  end

  def close_with_escape
    page.send_keys(:escape)
    expect(page).to have_no_field("Filter statuses")
  end

  def expect_pill(label)
    expect(page).to have_css(
      "button[aria-label='Change status']", text: label
    )
    expect(page).to have_no_field("Filter statuses")
  end

  def expect_menu_under_pill
    rects = page.evaluate_script(<<~JS)
      (() => {
        const menu = document.querySelector("[data-controller=status-menu]")
        const pill = document.querySelector("[aria-label='Change status']")
        return [pill.getBoundingClientRect(), menu.getBoundingClientRect()]
          .map((r) => [Math.round(r.left), Math.round(r.top)])
      })()
    JS
    expect(rects[1][0]).to eq(rects[0][0])
    expect(rects[1][1]).to be > rects[0][1]
  end

  def settled_scroll_y
    page.evaluate_script(<<~JS)
      new Promise((resolve) => {
        let last = window.scrollY
        let stable = 0
        const check = () => {
          stable = window.scrollY === last ? stable + 1 : 0
          last = window.scrollY
          if (stable >= 30) resolve(last)
          else requestAnimationFrame(check)
        }
        requestAnimationFrame(check)
      })
    JS
  end

  def entry_count
    Issues::ActivityEntry.count
  end

  def scrolls_sideways?
    page.evaluate_script(
      "document.documentElement.scrollWidth > " \
      "document.documentElement.clientWidth"
    )
  end

  it "picks another status, closes and keeps the scroll", :js do
    issue = create(:issue, :with_long_description)
    open_page(issue)
    page.execute_script(
      "window.oldPill = " \
      "document.querySelector('[aria-label=\"Change status\"]')"
    )
    page.execute_script("window.scrollTo(0, 400)")
    page.execute_script("window.oldPill.scrollIntoView({block: 'nearest'})")
    open_menu
    top = page.evaluate_script("window.scrollY")
    expect(top).to be > 0
    within("[data-controller=status-menu]") { click_button("Done") }

    expect(page).to have_css("aside", text: "Done")
    expect(page).to have_css("#issue_timeline", text: "Done")
    expect(page).to have_no_field("Filter statuses")
    expect(menu_open?).to be(false)
    expect(page.evaluate_script("window.scrollY")).to eq(top)
    expect(page.evaluate_script("document.body.contains(window.oldPill)"))
      .to be(true)
    expect(page).to have_no_css("[data-flash-type]")
  end

  it "picks by keyboard from the filter and from a focused row", :js do
    issue = create(:issue)
    open_page(issue)
    page.execute_script(
      "window.pageErrors = []; window.onerror = (m) => window.pageErrors.push(m)"
    )
    open_menu

    page.send_keys("zzz", :enter)
    expect(find_field("Filter statuses").value).to eq("zzz")
    expect(menu_open?).to be(true)
    ["x1", "0", "7"].each do |text|
      find_field("Filter statuses").fill_in(with: "")
      page.send_keys(text)
      expect(find_field("Filter statuses").value).to eq(text)
    end
    find_field("Filter statuses").fill_in(with: "")
    [:control, :alt, :meta].each do |modifier|
      find_field("Filter statuses").send_keys([modifier, "2"])
    end
    expect(menu_open?).to be(true)
    expect(entry_count).to eq(0)
    find_field("Filter statuses").fill_in(with: "rev")
    page.send_keys(:enter)

    expect_pill("In Review")
    open_menu
    page.send_keys("6")
    expect_pill("Cancelled")
    open_menu
    page.send_keys(:down, :down, :enter)
    expect_pill("Ready")
    open_menu
    page.send_keys(:down, "5")
    expect_pill("Done")
    open_menu
    page.send_keys("1")
    expect_pill("Backlog")
    open_menu
    expect(page).to have_css("[aria-current='true']", text: "Backlog")
    page.send_keys("1")
    expect_pill("Backlog")
    expect(page.evaluate_script("window.pageErrors")).to eq([])
    expect(entry_count).to eq(5)
  end

  it "moves focus with the arrows, wraps and keeps the page still", :js do
    issue = create(:issue, :with_long_description)
    open_page(issue)
    page.execute_script("window.scrollTo(0, 150)")
    open_with_s
    top = page.evaluate_script("window.scrollY")
    expect(top).to be > 0

    page.send_keys(:down)
    expect(active_label).to eq("Backlog")
    page.send_keys(:up)
    expect(active_label).to eq("Cancelled")
    page.send_keys(:down)
    expect(active_label).to eq("Backlog")
    page.send_keys(:down)
    expect(active_label).to eq("Ready")
    page.send_keys(:up)
    expect(active_label).to eq("Backlog")
    expect(page.evaluate_script("window.scrollY")).to eq(top)
    close_with_escape
    open_with_s
    page.send_keys("in")
    expect(labels).to eq(["In Progress", "In Review"])
    page.send_keys(:up)
    expect(active_label).to eq("In Review")
    page.send_keys(:down)
    expect(active_label).to eq("In Progress")
    expect(settled_scroll_y).to eq(top)
  end

  it "opens, closes and reopens fresh by click, key and S", :js do
    issue = create(:issue)
    open_page(issue)
    page.send_keys([:shift, "s"])
    expect(menu_open?).to be(false)
    find_field("Find a Parent Issue").click
    page.send_keys("s")
    expect(find_field("Find a Parent Issue").value).to eq("s")
    expect(menu_open?).to be(false)
    page.execute_script(
      "document.querySelector('[aria-label=\"Change status\"]').focus()"
    )

    page.send_keys(:enter)
    expect(page).to have_field("Filter statuses", focused: true)
    close_with_escape
    expect(page).to have_button("Change status", focused: true)
    page.send_keys(:space)
    expect(page).to have_field("Filter statuses", focused: true)
    close_with_escape
    open_menu
    expect(labels).to eq(Issue.statuses.values)
    find_field("Filter statuses").fill_in(with: "PROG")
    expect(labels).to eq(["In Progress"])
    find_field("Filter statuses").fill_in(with: "zzz")
    expect(labels).to eq([])
    expect(menu_open?).to be(true)
    find_field("Filter statuses").fill_in(with: "rev")
    close_with_escape
    expect(page).to have_button("Change status", focused: true)
    open_menu
    expect(find_field("Filter statuses").value).to eq("")
    expect(labels.size).to eq(6)
    find("h1").click
    expect(page).to have_no_field("Filter statuses")
    open_with_s
    expect_menu_under_pill
    page.send_keys("s")
    expect(find_field("Filter statuses").value).to eq("s")
    expect(menu_open?).to be(true)
    close_with_escape
    expect(page).to have_button("Change status", focused: true)
    open_with_s
    page.send_keys(:down)
    expect(active_label).to eq("Backlog")
    page.send_keys("s")

    expect(page).to have_no_field("Filter statuses")
    expect(entry_count).to eq(0)
  end

  it "opens no menu from a Sub-issue pill", :js do
    parent = create(:issue)
    create(:issue, :sibling_of, sibling: parent, parent:)
    open_page(parent)

    page.find("section", text: "Sub-issues")
      .find("span", text: "Backlog", match: :first).click

    expect(menu_open?).to be(false)
    expect(page).to have_no_field("Filter statuses")
    expect(entry_count).to eq(0)
  end

  it "fits a phone with no sideways scroll", :js do
    issue = create(:issue, :with_labels, :with_pr_url)
    login_as(issue.user)
    playwright.viewport_size = {width: 375, height: 800}
    visit(issue_path(issue))
    wait_for_stimulus("status-menu")

    open_menu

    right = page.evaluate_script(
      "document.querySelector('[data-controller=status-menu]')" \
      ".getBoundingClientRect().right"
    )
    expect(right).to be <= 375
    expect(scrolls_sideways?).to be(false)
  end
end

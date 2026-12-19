require "rails_helper"

RSpec.describe "Blocked indicator", type: :system do
  def block(blocker, blocked)
    create(:issues_link, source_issue: blocker, target_issue: blocked)
  end

  def seed
    user = create(:user)
    project = create(:issues_project, user:, key: "K")
    other = create(:issues_project, user:, key: "O")
    alpha = create(:issue, user:, project:, title: "Alpha", status: :ready)
    beta = create(:issue, user:, project:, title: "Beta", status: :in_review)
    gamma = create(:issue, user:, project:, title: "Gamma")
    old = create(:issue, user:, project:, title: "Old", status: :done)
    nix = create(:issue, user:, project:, title: "Nix", status: :cancelled)
    far = create(:issue, user:, project: other, title: "Far")
    waits = create(:issue, user:, project:, title: "Waits")
    also = create(:issue, user:, project:, title: "Also")
    free = create(:issue, user:, project:, title: "Free")
    [alpha, beta, gamma, old, nix, far].each { block(it, waits) }
    block(alpha, also)
    shipped = create(:issue, user:, project:, title: "Shipped", status: :done)
    block(alpha, shipped)
    login_as(user)
    {project:, waits:, also:, free:, alpha:, beta:, gamma:, shipped:}
  end

  def open_board(project)
    visit(project_path(project))
    wait_for_stimulus("card-panel")
  end

  def card(issue) = "[data-role=issue][data-issue-id='#{issue.id}']"

  def indicator(issue) = "#{card(issue)} [data-role=blocked-indicator]"

  def panel(issue) = "#blockers_issue_#{issue.id}"

  def open_panels
    page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-role=blockers-panel]:popover-open")]
        .map((panel) => panel.id)
    JS
  end

  def panel_open?(issue) = open_panels.include?("blockers_issue_#{issue.id}")

  def rows(issue)
    all("#{panel(issue)} li a").map { it.text.squish }
  end

  def hover(selector)
    x, y = center(box(selector))
    pw.mouse.move(x, y)
  end

  def move_to_empty_space
    pw.mouse.move(5, 500)
  end

  def active_text
    page.evaluate_script("document.activeElement.textContent").squish
  end

  def active_card_id
    page.evaluate_script(
      "document.activeElement.closest('[data-role=issue]')?.dataset.issueId"
    )
  end

  def focus_in_panel?
    page.evaluate_script(
      "!!document.activeElement.closest('[data-role=blockers-panel]')"
    )
  end

  def panel_beside?(issue)
    page.evaluate_script(<<~JS)
      (() => {
        const mark = document.querySelector("#{indicator(issue)}")
        const panel = document.querySelector("#{panel(issue)}")
        const m = mark.getBoundingClientRect()
        const p = panel.getBoundingClientRect()
        return p.top >= m.bottom - 1 && p.top - m.bottom < 40 &&
          p.left < m.right && p.right > m.left
      })()
    JS
  end

  def record_page_errors
    page.execute_script(<<~JS)
      window.pageErrors = []
      window.addEventListener("error", (event) => {
        window.pageErrors.push(event.message)
      })
      const report = console.error
      console.error = (...args) => {
        window.pageErrors.push(String(args[0]))
        report(...args)
      }
    JS
  end

  def remove(selector)
    page.execute_script("document.querySelector(\"#{selector}\").remove()")
  end

  def count_closes(issue)
    page.execute_script(<<~JS)
      window.closes = 0
      document.querySelector("#{panel(issue)}").addEventListener(
        "toggle", (event) => {
          if (event.newState === "closed") window.closes += 1
        }
      )
    JS
  end

  def hold_drag(selector, to_x, to_y)
    x, y = center(box(selector))
    pw.mouse.move(x, y)
    pw.mouse.down
    pw.mouse.move(x + 5, y + 5, steps: 5)
    pw.mouse.move(to_x, to_y, steps: 20)
    pw.mouse.move(to_x, to_y + 1, steps: 2)
    sleep(0.1)
  end

  it "lists the open blockers when the pointer hovers the indicator",
    :js do
    data = seed
    open_board(data[:project])

    hover(indicator(data[:waits]))

    expect(page).to have_css("#{panel(data[:waits])}:popover-open")
    expect(find(panel(data[:waits])).text.squish).to start_with(
      "K-6 is blocked by"
    )
    expect(rows(data[:waits])).to eq(
      ["K-1 Alpha", "K-2 Beta", "K-3 Gamma"]
    )
    icons = all("#{panel(data[:waits])} li svg").map { it["data-status-icon"] }
    expect(icons).to eq(%w[ready in_review backlog])
    expect(open_panels).to eq(["blockers_issue_#{data[:waits].id}"])
    expect(pw.locator(card(data[:waits])).aria_snapshot)
      .to include('link "K-6 Waits, blocked by 3 open Issues"')
  end

  it "keeps a hover panel open into the panel and closes it after leaving",
    :js do
    data = seed
    open_board(data[:project])

    hover(indicator(data[:waits]))
    page.execute_script(
      "document.querySelector('#{panel(data[:waits])} li a').focus()"
    )
    pw.locator(card(data[:also])).focus
    expect(active_card_id).to eq(data[:also].id.to_s)
    hover("#{panel(data[:waits])} li a")
    sleep(0.3)

    expect(panel_open?(data[:waits])).to be(true)
    hover(card(data[:waits]))
    expect(page).to have_no_css("#{panel(data[:waits])}:popover-open")
    hover(indicator(data[:waits]))
    expect(page).to have_css("#{panel(data[:waits])}:popover-open")
    hover("#{panel(data[:waits])} li a")
    move_to_empty_space
    expect(page).to have_no_css("#{panel(data[:waits])}:popover-open")
    hover(indicator(data[:waits]))
    expect(page).to have_css("#{panel(data[:waits])}:popover-open")
    move_to_empty_space
    hover(indicator(data[:waits]))
    sleep(0.3)
    expect(panel_open?(data[:waits])).to be(true)
  end

  it "opens one panel at a time and a row opens the blocker's page",
    :js do
    data = seed
    open_board(data[:project])

    hover(indicator(data[:waits]))
    expect(page).to have_css("#{panel(data[:waits])}:popover-open")
    hover(indicator(data[:also]))

    expect(page).to have_css("#{panel(data[:also])}:popover-open")
    expect(open_panels).to eq(["blockers_issue_#{data[:also].id}"])
    move_to_empty_space
    expect(page).to have_no_css("#{panel(data[:also])}:popover-open")
    hover(indicator(data[:waits]))
    expect(page).to have_css("#{panel(data[:waits])}:popover-open")
    pw.locator("#{panel(data[:waits])} li a").last.click
    expect(page).to have_current_path(issue_path(data[:gamma]))
    open_board(data[:project])
    hover(indicator(data[:waits]))
    expect(page).to have_css("#{panel(data[:waits])}:popover-open")
    pw.locator("#{panel(data[:waits])} li a").first.click
    expect(page).to have_current_path(issue_path(data[:alpha]))
  end

  it "pins the panel on a click without opening the Issue", :js do
    data = seed
    open_board(data[:project])

    find(indicator(data[:waits])).click

    expect(page).to have_css("#{panel(data[:waits])}:popover-open")
    expect(page).to have_current_path(project_path(data[:project]))
    find(indicator(data[:waits])).click
    move_to_empty_space
    sleep(0.3)
    expect(panel_open?(data[:waits])).to be(true)
    expect(page).to have_current_path(project_path(data[:project]))
    snapshot = pw.locator(panel(data[:waits])).aria_snapshot
    expect(snapshot)
      .to start_with("- group \"#{data[:waits].identifier} is blocked by\"")
    expect(snapshot).to include("- list:\n    - listitem:")
    hover(indicator(data[:waits]))
    move_to_empty_space
    sleep(0.3)
    expect(panel_open?(data[:waits])).to be(true)
    page.send_keys(:escape)
    expect(page).to have_no_css("#{panel(data[:waits])}:popover-open")
  end

  it "opens the Issue on a click elsewhere on a Blocked Card", :js do
    data = seed
    open_board(data[:project])
    find(indicator(data[:waits])).click
    expect(page).to have_css("#{panel(data[:waits])}:popover-open")

    pw.mouse.click(5, 500)

    expect(page).to have_no_css("#{panel(data[:waits])}:popover-open")
    pw.locator("#{card(data[:waits])} span.text-fg-muted").click
    expect(page).to have_current_path(issue_path(data[:waits]))
  end

  it "opens the Issue on a click on the title of a Blocked Card", :js do
    data = seed
    open_board(data[:project])
    x, y = center(box(card(data[:also])))

    pw.mouse.click(x + 60, y)

    expect(page).to have_current_path(issue_path(data[:also]))
  end

  it "replaces a pinned panel when another indicator is clicked", :js do
    data = seed
    open_board(data[:project])

    find(indicator(data[:waits])).click
    find(indicator(data[:also])).click

    expect(page).to have_css("#{panel(data[:also])}:popover-open")
    expect(open_panels).to eq(["blockers_issue_#{data[:also].id}"])
    expect(page).to have_current_path(project_path(data[:project]))
  end

  it "opens the panel on a tap and not the Issue", :js do
    data = seed
    open_board(data[:project])

    tap_card(indicator(data[:waits]))

    expect(page).to have_css("#{panel(data[:waits])}:popover-open")
    expect(page).to have_current_path(project_path(data[:project]))
  end

  it "closes a pinned panel when focus leaves it", :js do
    data = seed
    open_board(data[:project])
    hover(card(data[:waits]))
    page.send_keys("b")
    expect(page).to have_css("#{panel(data[:waits])}:popover-open")

    page.send_keys([:shift, :tab])

    expect(page).to have_no_css("#{panel(data[:waits])}:popover-open")
    expect(focus_in_panel?).to be(false)
    page.send_keys("b")
    expect(page).to have_css("#{panel(data[:waits])}:popover-open")
    page.send_keys(:tab, :tab, :tab, :tab)
    expect(page).to have_no_css("#{panel(data[:waits])}:popover-open")
    expect(focus_in_panel?).to be(false)
  end

  it "keeps a pinned panel open when focus returns to its Card", :js do
    data = seed
    open_board(data[:project])
    hover(card(data[:waits]))
    page.send_keys("b")
    expect(page).to have_css("#{panel(data[:waits])}:popover-open")
    expect(focus_in_panel?).to be(true)

    page.evaluate_script(
      "document.querySelector(\"#{card(data[:waits])}\").focus()"
    )

    expect(active_card_id).to eq(data[:waits].id.to_s)
    expect(focus_in_panel?).to be(false)
    expect(panel_open?(data[:waits])).to be(true)
  end

  it "forgets the hovered Card once the pointer leaves the Board", :js do
    data = seed
    open_board(data[:project])
    hover(card(data[:waits]))
    move_to_empty_space
    page.send_keys("j", "j")
    expect(active_card_id).to eq(data[:also].id.to_s)

    page.send_keys("b")

    expect(open_panels).to eq(["blockers_issue_#{data[:also].id}"])
  end

  it "closes a hover panel within the grace and not before it", :js do
    data = seed
    open_board(data[:project])
    hover(indicator(data[:waits]))
    expect(page).to have_css("#{panel(data[:waits])}:popover-open")
    count_closes(data[:waits])

    move_to_empty_space
    hover(indicator(data[:waits]))
    sleep(0.3)
    expect(page.evaluate_script("window.closes")).to eq(0)
    move_to_empty_space
    sleep(0.3)

    expect(panel_open?(data[:waits])).to be(false)
  end

  it "opens the hovered Card's panel on b and walks its rows", :js do
    data = seed
    open_board(data[:project])
    page.send_keys("j")
    expect(active_card_id).to eq(data[:free].id.to_s)

    hover(indicator(data[:waits]))
    expect(page).to have_css("#{panel(data[:waits])}:popover-open")
    page.send_keys("b")

    expect(active_text).to eq("K-1 Alpha")
    hover(card(data[:also]))
    sleep(0.3)
    expect(panel_open?(data[:waits])).to be(true)
    page.send_keys("b")
    expect(open_panels).to eq(["blockers_issue_#{data[:waits].id}"])
    expect(active_text).to eq("K-1 Alpha")
    page.send_keys("j", "j", "j")
    expect(active_text).to eq("K-3 Gamma")
    page.send_keys("k", "k", "k")
    expect(active_text).to eq("K-1 Alpha")
    page.send_keys("h", "l", [:shift, "j"])
    expect(active_text).to eq("K-1 Alpha")
    expect(focus_in_panel?).to be(true)
    page.send_keys("j", :enter)
    expect(page).to have_current_path(issue_path(data[:beta]))
  end

  it "opens the focused Card's panel on b and Escape returns to the Card",
    :js do
    data = seed
    open_board(data[:project])
    page.send_keys("j", "j")
    expect(active_card_id).to eq(data[:also].id.to_s)
    move_to_empty_space

    page.send_keys("b")

    expect(page).to have_css("#{panel(data[:also])}:popover-open")
    expect(active_text).to eq("K-1 Alpha")
    page.send_keys("j", "k")
    expect(rows(data[:also])).to eq(["K-1 Alpha"])
    expect(active_text).to eq("K-1 Alpha")
    page.send_keys(:escape)
    expect(page).to have_no_css("#{panel(data[:also])}:popover-open")
    expect(active_card_id).to eq(data[:also].id.to_s)
  end

  it "opens the focused Card's panel on b over an unblocked Card", :js do
    data = seed
    open_board(data[:project])
    record_page_errors
    hover(card(data[:free]))
    page.send_keys("b")
    expect(open_panels).to eq([])
    page.send_keys("j")
    expect(active_card_id).to eq(data[:free].id.to_s)
    page.send_keys("b")
    expect(open_panels).to eq([])
    page.send_keys("j")
    expect(active_card_id).to eq(data[:also].id.to_s)

    page.send_keys("b")

    expect(page).to have_css("#{panel(data[:also])}:popover-open")
    expect(active_text).to eq("K-1 Alpha")
    expect(panel_beside?(data[:also])).to be(true)
    move_to_empty_space
    sleep(0.3)
    expect(open_panels).to eq(["blockers_issue_#{data[:also].id}"])
    page.send_keys(:escape)
    expect(active_card_id).to eq(data[:also].id.to_s)
    hover(card(data[:waits]))
    page.send_keys("b")
    expect(open_panels).to eq(["blockers_issue_#{data[:waits].id}"])
    expect(page.evaluate_script("window.pageErrors")).to eq([])
  end

  it "ignores a hovered Card that leaves the page on b", :js do
    data = seed
    open_board(data[:project])
    record_page_errors
    page.send_keys("j", "j")
    expect(active_card_id).to eq(data[:also].id.to_s)
    hover(card(data[:waits]))
    remove(card(data[:waits]))

    page.send_keys("b")

    expect(open_panels).to eq(["blockers_issue_#{data[:also].id}"])
    page.send_keys(:escape)
    hover(card(data[:also]))
    remove(card(data[:also]))
    page.execute_script("document.activeElement.blur()")
    page.send_keys("b")
    expect(open_panels).to eq([])
    expect(page.evaluate_script("window.pageErrors")).to eq([])
  end

  it "returns focus to a hovered Card on Escape", :js do
    data = seed
    open_board(data[:project])
    hover(card(data[:waits]))

    page.send_keys("b")
    expect(page).to have_css("#{panel(data[:waits])}:popover-open")
    page.send_keys(:escape)

    expect(page).to have_no_css("#{panel(data[:waits])}:popover-open")
    expect(active_card_id).to eq(data[:waits].id.to_s)
  end

  it "closes the panel on Tab from its last row", :js do
    data = seed
    open_board(data[:project])
    page.send_keys("j", "j")
    page.send_keys("b")
    expect(page).to have_css("#{panel(data[:also])}:popover-open")

    page.send_keys(:tab)

    expect(page).to have_no_css("#{panel(data[:also])}:popover-open")
    expect(focus_in_panel?).to be(false)
  end

  it "opens no panel until b applies, then follows a row", :js do
    data = seed
    open_board(data[:project])
    page.send_keys("b")
    expect(open_panels).to eq([])
    hover(card(data[:free]))
    page.send_keys("b")
    expect(open_panels).to eq([])
    hover(card(data[:shipped]))
    page.send_keys("b")
    expect(open_panels).to eq([])
    expect(page).to have_no_css(
      "#{card(data[:shipped])} [data-role=blocked-indicator]"
    )
    move_to_empty_space
    page.send_keys("j")
    expect(active_card_id).to eq(data[:free].id.to_s)
    page.send_keys("b")
    expect(open_panels).to eq([])

    hover(card(data[:waits]))
    page.send_keys([:shift, "b"])
    page.send_keys([modifier_key.downcase.to_sym, "b"])
    expect(open_panels).to eq([])
    page.send_keys("b")
    expect(page).to have_css("#{panel(data[:waits])}:popover-open")
    expect(active_text).to eq("K-1 Alpha")
    page.send_keys(:enter)
    expect(page).to have_current_path(issue_path(data[:alpha]))
  end

  it "ignores b in a text field and under a dialog", :js do
    data = seed
    open_board(data[:project])
    hover(card(data[:waits]))

    page.send_keys("?")
    expect(page).to have_css("dialog[open]")
    page.send_keys("b")
    expect(open_panels).to eq([])
    page.send_keys(:escape)
    expect(page).to have_no_css("dialog[open]")
    page.send_keys([modifier_key.downcase.to_sym, "k"])
    expect(page).to have_css("dialog[open] input")
    page.send_keys("b")
    expect(open_panels).to eq([])
    expect(find("dialog[open] input").value).to eq("b")
  end

  it "keeps Tab and J and K on the Cards alone", :js do
    data = seed
    open_board(data[:project])

    page.send_keys("j", "j")
    expect(active_card_id).to eq(data[:also].id.to_s)
    page.send_keys(:tab)
    expect(active_card_id).to eq(data[:waits].id.to_s)
    page.send_keys("k")
    expect(active_card_id).to eq(data[:also].id.to_s)
    expect(page).to have_no_css(
      "[data-role=issue] a, [data-role=issue] button, [data-role=issue] " \
      "[tabindex]"
    )
  end

  it "closes panels when a drag starts and opens none until the drop",
    :js do
    data = seed
    open_board(data[:project])
    hover(indicator(data[:waits]))
    expect(page).to have_css("#{panel(data[:waits])}:popover-open")

    x, y = center(box(card(data[:free])))
    hold_drag(card(data[:free]), x + 300, y)
    expect(page).to have_no_css("#{panel(data[:waits])}:popover-open")
    x, y = center(box(indicator(data[:also])))
    pw.mouse.move(x, y, steps: 10)
    sleep(0.3)
    expect(open_panels).to eq([])
    pw.mouse.up
    sleep(0.3)
    hover(indicator(data[:also]))
    expect(page).to have_css("#{panel(data[:also])}:popover-open")
  end

  it "closes a pinned panel when a drag starts on another Card", :js do
    data = seed
    open_board(data[:project])
    find(indicator(data[:waits])).click
    expect(page).to have_css("#{panel(data[:waits])}:popover-open")

    x, y = center(box(card(data[:free])))
    hold_drag(card(data[:free]), x + 300, y)

    expect(open_panels).to eq([])
    pw.mouse.up
  end
end

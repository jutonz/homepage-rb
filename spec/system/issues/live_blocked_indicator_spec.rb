require "rails_helper"

RSpec.describe "Blocked indicator live updates",
  :js, :real_cable, type: :system do
  def block(blocker, blocked)
    create(:issues_link, source_issue: blocker, target_issue: blocked)
  end

  def card(issue) = "[data-role=issue][data-issue-id='#{issue.id}']"

  def indicator(issue) = "#{card(issue)} [data-role=blocked-indicator]"

  def blocked_text(issue) = "#{card(issue)} [data-role=blocked-text]"

  def panel(issue) = "#blockers_issue_#{issue.id}"

  def rows(issue)
    all("#{panel(issue)} li a", visible: :all).map { it.text(:all).squish }
  end

  def panel_open?(issue)
    page.evaluate_script(
      "!!document.querySelector('#{panel(issue)}:popover-open')"
    )
  end

  def panel_beside_card?(issue)
    page.evaluate_script(<<~JS)
      (() => {
        const card = document.querySelector("#{card(issue)}")
        const panel = document.querySelector("#{panel(issue)}")
        const c = card.getBoundingClientRect()
        const p = panel.getBoundingClientRect()
        return p.top > c.top && p.left >= c.left && p.left < c.right
      })()
    JS
  end

  def refreshes = page.evaluate_script("window.refreshes")

  def column_ids(status)
    all("[data-issue-board-target=column][data-status=#{status}] " \
      "[data-role=issue]").map { it["data-issue-id"].to_i }
  end

  def open_board(project)
    pw.add_init_script(script: <<~JS)
      window.refreshes = 0
      document.addEventListener("turbo:visit", (event) => {
        if (event.detail.action === "replace") window.refreshes += 1
      })
    JS
    visit(project_path(project))
    wait_for_stimulus("blockers-panel")
    expect(page).to have_css("turbo-cable-stream-source[connected]")
  end

  def change(issue, **attributes)
    issue.update!(**attributes)
    Issues::Broadcaster.issue_changed(issue)
  end

  def seed
    user = create(:user)
    project = create(:issues_project, user:, key: "K")
    {user:, project:}
  end

  it "updates an open panel in place, then clears and restores it" do
    user, project = seed.values_at(:user, :project)
    one = create(:issue, user:, project:, title: "One", status: :ready)
    two = create(:issue, user:, project:, title: "Two", status: :ready)
    three = create(:issue, user:, project:, title: "Three", status: :ready)
    waits = create(:issue, user:, project:, title: "Waits")
    [one, two, three].each { block(it, waits) }
    login_as(user)
    open_board(project)
    before = column_ids(:backlog)
    find(indicator(waits)).click
    expect(panel_open?(waits)).to be(true)
    expect(rows(waits).size).to eq(3)

    change(two, status: :done)

    expect(page).to have_no_css(
      "#{panel(waits)} li", text: "Two", visible: :all
    )
    expect(rows(waits)).to eq(["K-1 One", "K-3 Three"])
    expect(panel_open?(waits)).to be(true)
    expect(page).to have_css(
      blocked_text(waits), text: "blocked by 2 open Issues", visible: :all
    )
    expect(column_ids(:backlog)).to eq(before)

    pw.locator(card(waits)).focus
    page.execute_script(
      "document.querySelector(\"#{card(waits)}\").__kept = true"
    )
    change(one, title: "One renamed")

    expect(page).to have_css(
      "#{panel(waits)} li", text: "One renamed", visible: :all
    )
    kept_and_focused = page.evaluate_script(<<~JS)
      (() => {
        const node = document.querySelector("#{card(waits)}")
        return node.__kept === true && document.activeElement === node
      })()
    JS
    expect(kept_and_focused).to be(true)

    change(one, status: :cancelled)

    expect(page).to have_css(
      blocked_text(waits), text: "blocked by 1 open Issue", visible: :all
    )
    expect(rows(waits)).to eq(["K-3 Three"])

    change(three, status: :done)

    expect(page).to have_no_css(indicator(waits))
    expect(page).to have_no_css(blocked_text(waits), visible: :all)
    expect(page).to have_no_css(panel(waits), visible: :all)

    change(three, status: :ready)

    expect(page).to have_css(indicator(waits))
    find(indicator(waits)).click
    expect(page).to have_css("#{panel(waits)}:popover-open")
    expect(rows(waits)).to eq(["K-3 Three"])
    expect(refreshes).to eq(0)
  end

  it "gives a Card that unblocks and reblocks itself a working panel" do
    user, project = seed.values_at(:user, :project)
    holder = create(:issue, user:, project:, title: "Holder", status: :ready)
    waits = create(:issue, user:, project:, title: "Waits", status: :ready)
    block(holder, waits)
    login_as(user)
    open_board(project)
    expect(page).to have_css(indicator(waits))

    change(waits, status: :done)

    expect(page).to have_css(
      "[data-status=done] #{card(waits)}"
    )
    expect(page).to have_no_css(indicator(waits))
    expect(page).to have_no_css(panel(waits), visible: :all)

    change(waits, status: :ready)

    expect(page).to have_css("[data-status=ready] #{indicator(waits)}")
    pw.locator(indicator(waits)).hover
    expect(page).to have_css("#{panel(waits)}:popover-open")
    pw.mouse.move(0, 0)
    expect(page).to have_no_css("#{panel(waits)}:popover-open")
    find(indicator(waits)).click
    expect(page).to have_css("#{panel(waits)}:popover-open")
    expect(rows(waits)).to eq(["K-1 Holder"])

    change(waits, status: :cancelled)

    expect(page).to have_css("[data-status=cancelled] #{card(waits)}")
    expect(page).to have_no_css(indicator(waits))
    expect(page).to have_no_css(panel(waits), visible: :all)

    change(waits, status: :in_progress)

    expect(page).to have_css("[data-status=in_progress] #{indicator(waits)}")
    pw.locator(card(waits)).focus
    pw.keyboard.press("b")
    expect(page).to have_css("#{panel(waits)}:popover-open")
    expect(refreshes).to eq(0)
  end

  it "keeps a closed panel closed when its Card is placed again" do
    user, project = seed.values_at(:user, :project)
    holder = create(:issue, user:, project:, title: "Holder", status: :ready)
    waits = create(:issue, user:, project:, title: "Waits", status: :ready)
    block(holder, waits)
    login_as(user)
    open_board(project)
    expect(page).to have_css(indicator(waits))

    change(waits, status: :in_progress)

    expect(page).to have_css(
      "[data-status=in_progress] #{indicator(waits)}"
    )
    expect(panel_open?(waits)).to be(false)
  end

  it "shows a Blocks link that an API call adds and removes" do
    user, project = seed.values_at(:user, :project)
    holder = create(:issue, user:, project:, title: "Holder", status: :ready)
    waits = create(:issue, user:, project:, title: "Waits")
    other = create(:issue, user:, project:, title: "Other", status: :ready)
    login_as(user)
    open_board(project)
    token = create(:api_token, user:).token
    port = Capybara.current_session.server.port
    api = lambda do |verb, source, target|
      uri = URI(
        "http://127.0.0.1:#{port}/api/issues/#{source.identifier}/links"
      )
      request = Net::HTTP.const_get(verb.to_s.capitalize).new(
        uri.path,
        "Authorization" => "Bearer #{token}",
        "Content-Type" => "application/json"
      )
      request.body = {type: "blocks", issue: target.identifier}.to_json
      Net::HTTP.start(uri.host, uri.port) { it.request(request) }
    end
    expect(page).to have_no_css(indicator(waits))
    second_tab = open_new_window
    within_window(second_tab) { open_board(project) }

    expect(api.call(:post, holder, waits).code).to eq("201")

    expect(page).to have_css(indicator(waits))
    within_window(second_tab) do
      expect(page).to have_css(indicator(waits))
    end
    find(indicator(waits)).click
    expect(page).to have_css("#{panel(waits)}:popover-open")
    expect(rows(waits)).to eq(["K-1 Holder"])

    expect(api.call(:post, other, waits).code).to eq("201")

    expect(page).to have_css(
      blocked_text(waits), text: "blocked by 2 open Issues", visible: :all
    )
    expect(rows(waits)).to eq(["K-1 Holder", "K-3 Other"])
    expect(panel_open?(waits)).to be(true)
    expect(panel_beside_card?(waits)).to be(true)
    within_window(second_tab) do
      expect(page).to have_css(
        blocked_text(waits), text: "blocked by 2 open Issues", visible: :all
      )
    end

    expect(api.call(:delete, holder, waits).code).to eq("204")

    expect(page).to have_css(
      blocked_text(waits), text: "blocked by 1 open Issue", visible: :all
    )
    expect(rows(waits)).to eq(["K-3 Other"])

    expect(api.call(:delete, other, waits).code).to eq("204")

    expect(page).to have_no_css(indicator(waits))
    expect(page).to have_no_css(panel(waits), visible: :all)
    expect(refreshes).to eq(0)
  end

  it "leaves a Card alone when the blocker is in another Project" do
    user, project = seed.values_at(:user, :project)
    elsewhere = create(:issues_project, user:, key: "E")
    far = create(:issue, user:, project: elsewhere, status: :ready)
    waits = create(:issue, user:, project:, title: "Waits")
    near = create(:issue, user:, project:, title: "Near", status: :ready)
    block(far, waits)
    block(near, waits)
    login_as(user)
    open_board(project)
    expect(page).to have_css(
      blocked_text(waits), text: "1 open Issue", visible: :all
    )

    change(far, status: :done)
    change(far, status: :ready)
    change(near, title: "Near2")

    expect(page).to have_css(
      "#{panel(waits)} li", text: "Near2", visible: :all
    )
    expect(page).to have_css(
      blocked_text(waits), text: "1 open Issue", visible: :all
    )
    expect(rows(waits)).to eq(["K-2 Near2"])
    expect(refreshes).to eq(0)
  end

  it "ignores an update for a Card that the Board does not show" do
    user, project = seed.values_at(:user, :project)
    blocker = create(:issue, user:, project:, status: :ready)
    gone = create(:issue, user:, project:)
    waits = create(:issue, user:, project:)
    block(blocker, gone)
    block(blocker, waits)
    login_as(user)
    open_board(project)
    page.execute_script(<<~JS)
      window.pageErrors = []
      const report = console.error
      console.error = (...args) => {
        window.pageErrors.push(String(args[0]))
        report(...args)
      }
      document.querySelector("#{card(gone)}").remove()
    JS

    change(blocker, status: :done)

    expect(page).to have_no_css(indicator(waits))
    expect(page.evaluate_script("window.pageErrors")).to eq([])
  end
end

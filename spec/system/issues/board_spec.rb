require "rails_helper"

RSpec.describe "Issue Board", type: :system do
  def seed
    user = create(:user)
    project = create(:issues_project, user:, key: "B")
    other = create(:issues_project, user:, key: "O")
    bystander = create(:issue, user:, project: other, title: "Other")
    [:C, :B, :A].each { create(:issue, user:, project:, title: it.to_s) }
    ready = create(:issue, user:, project:, title: "R", status: :ready)
    login_as(user)
    {project:, bystander:, ready:}
  end

  def open_board(project)
    visit(project_path(project))
    wait_for_stimulus("issue-board")
  end

  def issue(title) = Issue.find_by!(title:)

  def card(title) = "[data-issue-id='#{issue(title).id}']"

  def column(status) = "[data-issue-board-target=column][data-status=#{status}]"

  def titles(status)
    selector = "#{column(status)} [data-role=issue]"
    page.evaluate_script(
      "Array.from(document.querySelectorAll(#{selector.to_json}))" \
        ".map((card) => card.innerText)"
    ).map { it.squish.sub(/\AB-\d+ /, "") }
  end

  def order(project)
    project.issues.order(:position).pluck(:title)
  end

  def statuses(*names)
    names.to_h { [it, issue(it).status] }
  end

  def focused_title
    focused_row_text("issue").sub(/\AB-\d+ /, "")
  end

  def drag(title, to_x, to_y)
    x, y = center(box(card(title)))
    pw.mouse.move(x, y)
    pw.mouse.down
    pw.mouse.move(x + 5, y + 5, steps: 5)
    pw.mouse.move(to_x, to_y, steps: 20)
    pw.mouse.move(to_x, to_y + 1, steps: 2)
    # SortableJS fallback mode picks the drop place on a 50 ms poll, and
    # mouseup does not sample again. Hold for two polls before release.
    sleep(0.1)
    pw.mouse.up
  end

  def drag_out_and_back(title, over)
    x, y = center(box(card(title)))
    target = box(card(over))
    pw.mouse.move(x, y)
    pw.mouse.down
    pw.mouse.move(target["x"] + 20, target["y"] + 5, steps: 20)
    pw.mouse.move(x, y, steps: 20)
    pw.mouse.move(x, y + 1, steps: 2)
    pw.mouse.up
  end

  def drag_to_top_of(title, moving)
    target = box(card(title))
    drag(moving, target["x"] + 20, target["y"] + 5)
  end

  def drag_to_bottom_of(title, moving)
    target = box(card(title))
    drag(moving, target["x"] + 20, target["y"] + target["height"] - 5)
  end

  def drag_into(status, moving)
    x, y = center(box(column(status)))
    drag(moving, x, y)
  end

  def touch_drag(title, to_x, to_y, hold: 0.3)
    session = cdp
    x, y = center(box(card(title)))
    touch(session, "touchStart", x, y)
    sleep(hold)
    10.times do |i|
      touch(
        session, "touchMove",
        x + (to_x - x) * (i + 1) / 10.0, y + (to_y - y) * (i + 1) / 10.0
      )
    end
    touch(session, "touchMove", to_x, to_y + 1)
    touch(session, "touchEnd")
  end

  def settled(expected, within: 5)
    deadline = Time.current + within
    value = yield
    until value == expected || Time.current > deadline
      sleep(0.05)
      value = yield
    end
    value
  end

  def record_requests
    bodies = []
    pw.route(
      "**/issues/*/position",
      ->(route, request) {
        bodies << request.post_data
        route.continue
      }
    )
    bodies
  end

  def flash_text
    "Could not move the Issue."
  end

  def body_child_count = page.evaluate_script("document.body.children.length")

  def failure_flashes
    page.all(
      "[data-role=flash-stack] [role=alert] [data-flash-type=alert]",
      text: flash_text
    )
  end

  it "reorders a card within its column and keeps it after a reload",
    :js do
    data = seed
    open_board(data[:project])

    drag_to_top_of("A", "C")

    expect(titles("backlog")).to eq(%w[C A B])
    expect(page).to have_current_path(project_path(data[:project]))
    expected = %w[R C A B]
    expect(settled(expected) { order(data[:project]) }).to eq(expected)
    expect(issue("C").status).to eq("backlog")
    expect(data[:bystander].reload.position).to eq(0)
    open_board(data[:project])
    expect(titles("backlog")).to eq(%w[C A B])
  end

  it "moves a card across columns to the top, middle and bottom", :js do
    data = seed
    project = data[:project]
    open_board(project)

    drag_to_top_of("R", "B")

    expect(titles("ready")).to eq(%w[B R])
    expect(settled("ready") { issue("B").status }).to eq("ready")
    expect(order(project)).to eq(%w[B R A C])
    drag_to_bottom_of("R", "A")
    expect(titles("ready")).to eq(%w[B R A])
    expect(settled("ready") { issue("A").status }).to eq("ready")
    expect(order(project)).to eq(%w[B R A C])
    drag_to_top_of("R", "C")
    expect(titles("ready")).to eq(%w[B C R A])
    expect(settled("ready") { issue("C").status }).to eq("ready")
    expect(order(project)).to eq(%w[B C R A])
    expect(page).to have_no_css("#{column("backlog")} [data-role=issue]")
    expect(data[:bystander].reload.status).to eq("backlog")
    open_board(project)
    expect(titles("ready")).to eq(%w[B C R A])
  end

  it "focuses the dropped card and shows the new status on its page", :js do
    data = seed
    open_board(data[:project])

    drag_to_top_of("R", "B")

    expect(settled("B") { focused_title }).to eq("B")
    page.send_keys("j")
    expect(focused_title).to eq("R")
    expect(settled("ready") { issue("B").status }).to eq("ready")
    visit(issue_path(issue("B")))
    expect(page).to have_content("Ready")
  end

  it "drops a card low in an empty column without changing the order",
    :js do
    data = seed
    project = data[:project]
    open_board(project)

    panel = box("section[aria-label='In Progress']")
    drag("R", panel["x"] + 20, panel["y"] + panel["height"] - 10)

    expect(titles("in_progress")).to eq(%w[R])
    expect(settled("in_progress") { issue("R").status }).to eq("in_progress")
    expect(order(project)).to eq(%w[R A B C])
    expect(statuses("A", "B", "C")).to eq(
      {"A" => "backlog", "B" => "backlog", "C" => "backlog"}
    )
    open_board(project)
    expect(titles("in_progress")).to eq(%w[R])
    expect(titles("backlog")).to eq(%w[A B C])
  end

  it "sends a before-side request for a drop onto a neighbour", :js do
    data = seed
    open_board(data[:project])
    bodies = record_requests

    drag_to_top_of("A", "B")

    expect(titles("backlog")).to eq(%w[B A C])
    expect(settled(1) { bodies.size }).to eq(1)
    expect(bodies.first).to include("side=before")
    expected = %w[R B A C]
    expect(settled(expected) { order(data[:project]) }).to eq(expected)
    expect(data[:bystander].reload.position).to eq(0)
  end

  it "moves and opens a card that has Labels", :js do
    user = create(:user)
    project = create(:issues_project, user:, key: "B")
    tagged = create(:issue, user:, project:, title: "Tagged")
    label = create(:issues_label, user:, name: "Bug")
    create(:issues_issue_label, issue: tagged, label:)
    login_as(user)
    open_board(project)

    drag_into("ready", "Tagged")

    expect(settled("ready") { tagged.reload.status }).to eq("ready")
    expect(page).to have_css(
      "#{column("ready")} #{card("Tagged")} ul[aria-label='Labels'] li",
      text: "Bug"
    )
    find(card("Tagged")).click
    expect(page).to have_current_path(issue_path(tagged))
  end

  it "opens the Issue on the first click after a drag that ends where it began",
    :js do
    data = seed
    open_board(data[:project])
    count_clicks
    x, y = center(box(card("B")))
    drag("B", x, y)

    find(card("A")).click

    expect(release_clicks).to eq(2)
    expect(page).to have_current_path(issue_path(issue("A")))
  end

  it "stays on the Board after a reorder within one status", :js do
    data = seed
    open_board(data[:project])
    click_on_release

    drag_to_top_of("A", "C")

    expect(turbo_clicks).to eq(0)
    expect(page).to have_current_path(project_path(data[:project]))
    expect(release_clicks).to eq(1)
    expect(titles("backlog")).to eq(%w[C A B])
    expected = %w[R C A B]
    expect(settled(expected) { order(data[:project]) }).to eq(expected)
  end

  it "stays on the Board after a drag that ends where it began", :js do
    data = seed
    open_board(data[:project])
    bodies = record_requests
    click_on_release

    drag_out_and_back("B", "A")

    expect(turbo_clicks).to eq(0)
    expect(page).to have_current_path(project_path(data[:project]))
    expect(release_clicks).to eq(1)
    expect(titles("backlog")).to eq(%w[A B C])
    expect(bodies).to eq([])
  end

  it "stays on the Board and saves after a touch drag", :js do
    data = seed
    open_board(data[:project])
    target = box(card("R"))
    count_clicks

    touch_drag("B", target["x"] + 20, target["y"] + 5)

    expect(settled("ready") { issue("B").status }).to eq("ready")
    expect(turbo_clicks).to eq(0)
    expect(page).to have_current_path(project_path(data[:project]))
    expect(titles("ready")).to eq(%w[B R])
  end

  it "opens the Issue on a tap after a touch drag", :js do
    data = seed
    open_board(data[:project])
    target = box(card("R"))
    touch_drag("B", target["x"] + 20, target["y"] + 5)
    expect(settled("ready") { issue("B").status }).to eq("ready")

    tap_card(card("A"))

    expect(page).to have_current_path(issue_path(issue("A")))
  end

  it "opens modified clicks in a new tab and the first plain click after a " \
    "drag", :js do
    data = seed
    open_board(data[:project])
    click_on_release
    drag_to_top_of("R", "B")
    expect(turbo_clicks).to eq(0)
    release_click_count = release_clicks

    modified = pw.context.expect_event("page") {
      pw.locator(card("A")).click(modifiers: [modifier_key])
    }
    middle = pw.context.expect_event("page") {
      pw.locator(card("C")).click(button: "middle")
    }
    find(card("B")).click

    expect(release_click_count).to eq(1)
    expect(settled("ready") { issue("B").status }).to eq("ready")
    expect(modified.url).to end_with(issue_path(issue("A")))
    expect(middle.url).to end_with(issue_path(issue("C")))
    expect(page).to have_current_path(issue_path(issue("B")))
  end

  it "puts the card back and flashes when the server refuses", :js do
    data = seed
    project = data[:project]
    open_board(project)
    pw.route(
      "**/issues/*/position",
      ->(route, _request) { route.fulfill(status: 422, body: "") }
    )

    children = body_child_count

    drag_to_top_of("R", "B")

    expect(page).to have_css("[data-role=flash]", text: flash_text)
    expect(failure_flashes.size).to eq(1)
    expect(body_child_count).to eq(children)
    expect(titles("backlog")).to eq(%w[A B C])
    expect(titles("ready")).to eq(%w[R])
    expect(focused_title).to eq("B")
    expect(order(project)).to eq(%w[R A B C])
    open_board(project)
    expect(titles("backlog")).to eq(%w[A B C])
  end

  it "undoes the refused move and the moves behind it, not saved ones",
    :js do
    data = seed
    project = data[:project]
    open_board(project)
    calls = []
    release = Queue.new
    pw.route(
      "**/issues/*/position",
      ->(route, request) {
        calls << request.post_data
        if calls.size == 1
          release.pop
          route.continue
        else
          route.fulfill(status: 422, body: "")
        end
      }
    )

    drag_into("in_progress", "A")
    drag_to_top_of("R", "B")
    drag_into("done", "C")
    expect(titles("done")).to eq(%w[C])
    release << true

    expect(page).to have_css("[data-role=flash]", text: flash_text)
    expect(titles("in_progress")).to eq(%w[A])
    expect(titles("backlog")).to eq(%w[B C])
    expect(titles("ready")).to eq(%w[R])
    expect(page).to have_no_css("#{column("done")} [data-role=issue]")
    expect(calls.size).to eq(2)
    expect(issue("A").status).to eq("in_progress")
    expect(statuses("B", "C")).to eq({"B" => "backlog", "C" => "backlog"})
  end

  it "persists three quick drags in the order they were made", :js do
    data = seed
    project = data[:project]
    open_board(project)
    pw.route(
      "**/issues/*/position",
      ->(route, _request) {
        sleep(0.3)
        route.continue
      }
    )

    drag_into("in_progress", "A")
    expect(settled(%w[A]) { titles("in_progress") }).to eq(%w[A])
    drag_to_top_of("R", "B")
    expect(settled(%w[B R]) { titles("ready") }).to eq(%w[B R])
    drag_to_top_of("A", "C")
    expect(settled(%w[C A]) { titles("in_progress") }).to eq(%w[C A])

    expect(settled("in_progress") { issue("C").status }).to eq("in_progress")
    expect(statuses("A", "B", "C")).to eq(
      {"A" => "in_progress", "B" => "ready", "C" => "in_progress"}
    )
    expect(order(project)).to eq(%w[B R C A])
    open_board(project)
    expect(titles("in_progress")).to eq(%w[C A])
    expect(titles("ready")).to eq(%w[B R])
  end

  it "moves a card by touch after a press and not on a quick swipe",
    :js do
    data = seed
    project = data[:project]
    open_board(project)
    bodies = record_requests
    session = cdp
    x, y = center(box(card("C")))
    touch(session, "touchStart", x, y)
    5.times { |i| touch(session, "touchMove", x + 60 * (i + 1), y) }
    touch(session, "touchEnd")
    sleep(0.3)

    expect(titles("backlog")).to eq(%w[A B C])
    expect(bodies).to eq([])
    target = box(card("R"))
    touch_drag("C", target["x"] + 20, target["y"] + 5)
    expect(titles("ready")).to eq(%w[C R])
    expect(settled("ready") { issue("C").status }).to eq("ready")
    target = box(card("R"))
    touch_drag("A", target["x"] + 20, target["y"] + 5)
    expect(settled(%w[C A R]) { titles("ready") }).to eq(%w[C A R])
    expect(bodies.size).to eq(2)
    expect(data[:bystander].reload.status).to eq("backlog")
  end

  it "walks the Board with J, K, H, L and opens a card with Enter", :js do
    user = create(:user)
    project = create(:issues_project, user:, key: "B")
    [:c3, :c2, :c1].each { create(:issue, user:, project:, title: it.to_s) }
    [:p2, :p1].each do
      create(
        :issue, user:, project:, title: it.to_s, status: :in_progress
      )
    end
    create(:issue, user:, project:, title: "d1", status: :done)
    login_as(user)
    open_board(project)

    page.send_keys("h", "l")
    expect(focused_title).to eq("")
    page.send_keys("k")
    expect(focused_title).to eq("c1")
    page.send_keys("k")
    expect(focused_title).to eq("c1")
    page.send_keys("j", "j", "j")
    expect(focused_title).to eq("c3")
    page.send_keys("l")
    expect(focused_title).to eq("p2")
    page.send_keys("h")
    expect(focused_title).to eq("c2")
    page.send_keys("h")
    expect(focused_title).to eq("c2")
    page.send_keys("l", "l")
    expect(focused_title).to eq("d1")
    page.send_keys("l")
    expect(focused_title).to eq("d1")
    page.send_keys(:enter)
    expect(page).to have_current_path(issue_path(issue("d1")))
  end

  it "starts J on the first card of the first column that has cards", :js do
    user = create(:user)
    project = create(:issues_project, user:, key: "B")
    create(:issue, user:, project:, title: "only", status: :in_review)
    login_as(user)
    open_board(project)

    page.send_keys("j")

    expect(focused_title).to eq("only")
  end

  it "moves a card to the bottom of its column", :js do
    data = seed
    open_board(data[:project])

    drag_to_bottom_of("C", "A")

    expect(titles("backlog")).to eq(%w[B C A])
    expected = %w[R B C A]
    expect(settled(expected) { order(data[:project]) }).to eq(expected)
  end

  it "puts a card back within its column when the server refuses", :js do
    data = seed
    open_board(data[:project])
    pw.route(
      "**/issues/*/position",
      ->(route, _request) { route.fulfill(status: 422, body: "") }
    )

    drag_to_top_of("A", "C")

    expect(page).to have_css("[data-role=flash]", text: flash_text)
    expect(titles("backlog")).to eq(%w[A B C])
    expect(focused_title).to eq("C")
  end

  it "puts the card back when the request does not reach the server", :js do
    data = seed
    project = data[:project]
    open_board(project)
    pw.route("**/issues/*/position", ->(route, _request) { route.abort })
    children = body_child_count

    drag_to_top_of("R", "B")

    expect(page).to have_css("[data-role=flash]", text: flash_text)
    expect(failure_flashes.size).to eq(1)
    expect(body_child_count).to eq(children)
    expect(titles("backlog")).to eq(%w[A B C])
    expect(titles("ready")).to eq(%w[R])
    expect(order(project)).to eq(%w[R A B C])
  end

  def metrics(status)
    result = page.evaluate_script(<<~JS)
      (() => {
        const list = document.querySelector(
          "#{column(status)}"
        )
        const label = list.previousElementSibling.getBoundingClientRect()
        const root = document.querySelector("[data-controller~=issue-board]")
        return {
          clientHeight: list.clientHeight,
          columnHeight: list.parentElement.getBoundingClientRect().height,
          gap: window.innerHeight -
            list.parentElement.getBoundingClientRect().bottom,
          scrollHeight: list.scrollHeight,
          scrollTop: list.scrollTop,
          labelTop: label.top,
          pageHeight: document.documentElement.scrollHeight,
          innerHeight: window.innerHeight,
          scrollY: window.scrollY,
          rootScrollWidth: root.scrollWidth,
          rootClientWidth: root.clientWidth
        }
      })()
    JS
    result.symbolize_keys
  end

  def scroll_list(status, to)
    page.execute_script(
      "document.querySelector(\"#{column(status)}\").scrollTop = #{to}"
    )
  end

  def focused_visible?(status)
    page.evaluate_script(<<~JS)
      (() => {
        const list = document.querySelector("#{column(status)}")
        const card = document.activeElement
        const box = card.getBoundingClientRect()
        const area = list.getBoundingClientRect()
        return box.top >= area.top && box.bottom <= area.bottom
      })()
    JS
  end

  def focus_report(status)
    metrics(status).slice(:scrollTop, :scrollY, :pageHeight, :innerHeight)
      .merge(title: focused_title, visible: focused_visible?(status))
  end

  def open_long_board
    project = create(:issues_project, :long_board, key: "B")
    login_as(project.user)
    open_board(project)
  end

  it "keeps the page still and scrolls only a long column", :js do
    open_long_board
    short = metrics("ready")

    before = metrics("backlog")
    scroll_list("backlog", 200)
    after = metrics("backlog")

    expect(before[:scrollHeight]).to be > before[:clientHeight]
    expect(after[:scrollTop]).to be > 0
    expect(after[:labelTop]).to eq(before[:labelTop])
    expect(after[:scrollY]).to eq(0)
    expect(after[:pageHeight]).to eq(after[:innerHeight])
    expect(after[:gap]).to eq(40)
    expect(metrics("ready")[:scrollTop]).to eq(0)
    expect(short[:clientHeight]).to eq(before[:clientHeight])
  end

  it "keeps a minimum column height and scrolls the page", :js do
    open_long_board

    pw.set_viewport_size(width: 1400, height: 400)

    expect(settled(384) { metrics("ready")[:columnHeight] }).to eq(384)
    expect(metrics("ready")[:pageHeight]).to be > 400
  end

  it "scrolls a long column with J, K and H", :js do
    open_long_board
    shown = {}

    page.send_keys(*(["j"] * 15))
    shown[:j] = focus_report("backlog")
    page.send_keys(*(["k"] * 14))
    shown[:k] = focus_report("backlog")
    page.send_keys(*(["j"] * 20), "l")
    page.send_keys("h")
    shown[:h] = focus_report("backlog")

    expect(shown[:j]).to include(title: "L5", visible: true)
    expect(shown[:j][:scrollTop]).to be > 0
    expect(shown[:j][:scrollY]).to eq(0)
    expect(shown[:k]).to include(title: "L19", visible: true)
    expect(shown[:h][:title]).to start_with("L")
    expect(shown[:h]).to include(visible: true, scrollY: 0)
    expect(shown[:h][:pageHeight]).to eq(shown[:h][:innerHeight])
  end

  it "drops a card below the last card of a scrolled long column", :js do
    open_long_board
    scroll_list("backlog", 100_000)
    area = box("section[aria-label='Backlog']")

    x, y = center(box(card("S")))
    pw.mouse.move(x, y)
    pw.mouse.down
    pw.mouse.move(x + 5, y + 5, steps: 5)
    pw.mouse.move(area["x"] + 20, area["y"] + area["height"] - 3, steps: 20)
    pw.mouse.move(area["x"] + 20, area["y"] + area["height"] - 2, steps: 2)
    sleep(0.3)
    pw.mouse.up

    expect(settled("S") { titles("backlog").last }).to eq("S")
    expect(settled("backlog") { issue("S").status }).to eq("backlog")
  end

  it "scrolls a long column while a card is held near its bottom", :js do
    open_long_board
    area = box(column("backlog"))
    x, y = center(box(card("S")))
    pw.mouse.move(x, y)
    pw.mouse.down
    pw.mouse.move(x + 5, y + 5, steps: 5)
    edge = area["y"] + area["height"] - 10
    pw.mouse.move(area["x"] + 20, edge, steps: 20)
    10.times do
      pw.mouse.move(area["x"] + 20, edge + 1, steps: 2)
      pw.mouse.move(area["x"] + 20, edge, steps: 2)
      sleep(0.1)
    end

    scrolled = settled(true) { metrics("backlog")[:scrollTop] > 0 }
    pw.mouse.up

    expect(scrolled).to be(true)
    expect(settled("backlog") { issue("S").status }).to eq("backlog")
    expect(metrics("backlog")[:scrollY]).to eq(0)
  end

  def ring_visible?(status)
    page.evaluate_script(<<~JS)
      (() => {
        const list = document.querySelector("#{column(status)}")
        const box = document.activeElement.getBoundingClientRect()
        const area = list.getBoundingClientRect()
        const ring = 4
        return box.top - ring >= area.top &&
          box.bottom + ring <= area.bottom &&
          box.left - ring >= area.left &&
          box.right + ring <= area.left + list.clientWidth
      })()
    JS
  end

  it "keeps the focus ring inside a long column on each J and K", :js do
    open_long_board

    clipped = []
    20.times do
      page.send_keys("j")
      clipped << focused_title unless ring_visible?("backlog")
    end
    19.times do
      page.send_keys("k")
      clipped << focused_title unless ring_visible?("backlog")
    end

    expect(clipped).to eq([])
  end

  it "shows the refused-drop flash fixed above the Board", :js do
    open_long_board
    pw.set_viewport_size(width: 1400, height: 500)
    pw.route(
      "**/issues/*/position",
      ->(route, _request) { route.fulfill(status: 422, body: "") }
    )
    page.execute_script("window.scrollTo(0, 100000)")

    drag_into("in_progress", "S")

    expect(page).to have_css("[data-role=flash]", text: flash_text)
    flash = page.evaluate_script(<<~JS)
      (() => {
        const box = document.querySelector("[data-role=flash]")
          .getBoundingClientRect()
        const hit = document.elementFromPoint(
          box.left + box.width / 2, box.top + box.height / 2
        )
        return {
          gap: window.innerHeight - box.bottom,
          onTop: !!hit.closest("[data-role=flash]"),
          scrolled: window.scrollY > 0
        }
      })()
    JS
    expect(flash).to eq({"gap" => 80, "onTop" => true, "scrolled" => true})
  end

  it "stacks the failure Flash of each refused move", :js do
    open_board(seed[:project])
    pw.route(
      "**/issues/*/position",
      ->(route, _request) { route.fulfill(status: 422, body: "") }
    )
    playwright.clock.install

    drag_to_top_of("A", "C")
    expect(failure_flashes.size).to eq(1)
    drag_to_top_of("B", "C")

    expect(page).to have_css("[data-role=flash]", count: 2)
    expect(failure_flashes.size).to eq(2)
    boxes = flash_geometry
    expect(boxes.map { it["onTop"] }).to eq([true, true])
    expect(boxes[1]["top"] - boxes[0]["bottom"]).to eq(12)
  end

  it "stacks a refused-move Flash below a server Flash", :js do
    data = seed
    playwright.clock.install
    visit(edit_project_path(data[:project]))
    click_button("Update Project")
    expect(page).to have_css(
      "[data-role=flash]", text: "Project was successfully updated."
    )
    wait_for_stimulus("issue-board")
    pw.route(
      "**/issues/*/position",
      ->(route, _request) { route.fulfill(status: 422, body: "") }
    )

    drag_to_top_of("A", "C")

    expect(page).to have_css("[data-role=flash]", count: 2)
    boxes = flash_geometry
    expect(boxes.map { it["text"] }).to eq(
      ["Project was successfully updated.", flash_text]
    )
    expect(boxes.map { it["onTop"] }).to eq([true, true])
    expect(boxes[1]["top"] - boxes[0]["bottom"]).to eq(12)
  end

  it "names each column heading with its bare status label", :js do
    data = seed

    open_board(data[:project])

    counts = Issue.statuses.values.map {
      pw.get_by_role("heading", name: it, exact: true).count
    }
    expect(counts).to eq([1] * 6)
  end

  it "names each column plus and opens the form with its status", :js do
    data = seed

    open_board(data[:project])

    names = Issue.statuses.values.map { "New Issue in #{it}" }
    counts = names.map { pw.get_by_role("link", name: it, exact: true).count }
    expect(counts).to eq([1] * 6)
    expect(all("a[title^='New Issue in']").map { it["title"] }).to eq(names)
    pw.get_by_role("link", name: "New Issue in In Review").click
    expect(page).to have_select("Status", selected: "In Review")
    fill_in("Title", with: "From the plus")
    click_button("Create Issue")
    expect(page).to have_content("Issue was successfully created.")
    created = Issue.find_by!(title: "From the plus")
    expect([created.project, created.status]).to eq(
      [data[:project], "in_review"]
    )
    expect(created.activity_entries.pluck(:kind)).to eq(["created"])
    visit(project_path(data[:project]))
    expect(titles("in_review")).to eq(["From the plus"])
  end

  it "reaches the plus by Tab and opens the form with Enter", :js do
    project = create(:issues_project, user: create(:user), key: "B")
    login_as(project.user)

    open_board(project)

    20.times do
      break if page.evaluate_script(
        "document.activeElement.title"
      ) == "New Issue in Ready"

      pw.keyboard.press("Tab")
    end
    expect(page.evaluate_script("document.activeElement.title")).to eq(
      "New Issue in Ready"
    )
    pw.keyboard.press("Enter")
    expect(page).to have_select("Status", selected: "Ready")
    expect(page).to have_current_path(
      new_project_issue_path(project, issue: {status: "ready"})
    )
  end

  it "keeps J, K, H and L and drag away from the plus", :js do
    data = seed

    open_board(data[:project])

    plus = "a[title='New Issue in Ready']"
    page.execute_script("document.querySelector(\"#{plus}\").focus()")
    %w[j k].each do |key|
      pw.keyboard.press(key)
      expect(focused_title).to eq(titles("backlog").first)
      page.execute_script("document.querySelector(\"#{plus}\").focus()")
    end
    %w[h l].each do |key|
      pw.keyboard.press(key)
      expect(page.evaluate_script("document.activeElement.title")).to eq(
        "New Issue in Ready"
      )
      expect(page).to have_current_path(project_path(data[:project]))
    end
    pw.keyboard.press("j")
    pw.keyboard.press("l")
    expect(focused_row_text("issue")).not_to be_empty
    expect(page.evaluate_script("document.activeElement.title")).to eq("")
    page.execute_script("document.querySelector(\"#{plus}\").focus()")
    before = statuses("A", "R")
    x, y = center(box(plus))
    to = box(column("done"))
    pw.mouse.move(x, y)
    pw.mouse.down
    pw.mouse.move(to["x"] + 20, to["y"] + 40, steps: 20)
    pw.mouse.up
    expect(page).to have_css("[data-role=issue]", count: 4)
    expect(page).to have_current_path(project_path(data[:project]))
    expect(statuses("A", "R")).to eq(before)
    expect(titles("done")).to be_empty
    find(plus).click
    expect(page).to have_select("Status", selected: "Ready")
  end
end

require "rails_helper"

RSpec.describe "Issue Board paging", type: :system do
  def seed(done:, backlog: %w[Mover Mover2])
    user = create(:user)
    project = create(:issues_project, user:, key: "B")
    backlog.each_with_index do |title, position|
      create(:issue, user:, project:, title:, status: "backlog", position:)
    end
    insert_issues(project, done, status: "done", start: backlog.size)
    login_as(user)
    project
  end

  def open_board(project)
    pw.set_viewport_size({width: 2200, height: 900})
    visit(project_path(project))
    wait_for_stimulus("issue-board")
  end

  def column(status)
    "[data-issue-board-target=column][data-status=#{status}]"
  end

  def card(title) = "[data-issue-id='#{Issue.find_by!(title:).id}']"

  def card_titles(status)
    selector = "#{column(status)} [data-role=issue]"
    page.evaluate_script(<<~JS)
      Array.from(
        document.querySelectorAll(#{selector.to_json})
      ).map((card) =>
        card.querySelector("span.text-fg-muted").nextSibling
          .textContent.trim()
      )
    JS
  end

  def empty_list?(status)
    page.evaluate_script(
      "document.querySelector(#{column(status).to_json}).matches(':empty')"
    )
  end

  def focused_text
    page.evaluate_script("document.activeElement.innerText").squish
  end

  def count(status) = card_titles(status).size

  def loader_id(project, status)
    Issues::BoardColumnLoaderComponent.frame_id(project, status)
  end

  def loader?(project, status)
    page.evaluate_script(
      "!!document.getElementById(#{loader_id(project, status).to_json})"
    )
  end

  def scroll_to_end(status)
    page.execute_script(
      "document.querySelector(#{column(status).to_json})" \
        ".parentElement.scrollTop = 1e6"
    )
  end

  def record_page_requests
    requests = []
    pw.route(
      "**/board_columns/**",
      ->(route, request) {
        requests << request.url
        route.continue
      }
    )
    requests
  end

  def frames_passed
    pw.evaluate(<<~JS)
      () => new Promise((resolve) => {
        requestAnimationFrame(() => requestAnimationFrame(resolve))
      })
    JS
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

  def done_order(project)
    project.issues.where(status: "done").order(:position).pluck(:title)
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

  def click_retry(project, status)
    page.execute_script(
      "document.getElementById(#{loader_id(project, status).to_json})" \
        ".querySelector('a').click()"
    )
  end

  def failure_text(project, status)
    page.evaluate_script(<<~JS)
      document.getElementById(#{loader_id(project, status).to_json})
        ?.querySelector("[data-role=page-failure]:not([hidden])")
        ?.innerText.replace(/\\s+/g, " ").trim() || null
    JS
  end

  it "pages a long column in, and still drops and moves with J", :js do
    project = seed(done: 120)
    open_board(project)
    expect(count("done")).to eq(50)
    expect(empty_list?("cancelled")).to be(true)

    scroll_to_end("done")

    expect(settled(100) { count("done") }).to eq(100)

    page.execute_script(
      "document.querySelector(#{card("D49").to_json}).focus()"
    )
    pw.keyboard.press("j")

    expect(settled(true) { focused_text.end_with?("D50") }).to be(true)
    pw.keyboard.press("k")
    expect(settled(true) { focused_text.end_with?("D49") }).to be(true)

    page.execute_script(
      "document.querySelector(#{card("D70").to_json})" \
        ".scrollIntoView({block: 'center'})"
    )
    target = box(card("D70"))
    drag("Mover", target["x"] + 20, target["y"] + 5)

    expect(settled(true) { done_order(project).include?("Mover") }).to be(true)
    order = done_order(project)
    at = order.index("Mover")
    expect(order.values_at(at - 1, at + 1)).to eq(%w[D69 D70])
    expect(loader?(project, "done")).to be(true)

    x, y = center(box(column("cancelled")))
    drag("Mover2", x, y)

    expect(settled("cancelled") { Issue.find_by!(title: "Mover2").status })
      .to eq("cancelled")
    expect(settled(%w[Mover2]) { card_titles("cancelled") })
      .to eq(%w[Mover2])
    expect(loader?(project, "done")).to be(true)

    scroll_to_end("done")

    expect(settled(121) { count("done") }).to eq(121)
    expect(card_titles("done")).to eq(done_order(project))
    expect(card_titles("done").tally.values.uniq).to eq([1])
    expect(loader?(project, "done")).to be(false)
  end

  it "loads the 51st Issue, with no loader after, and reaches it with J",
    :js do
    project = seed(done: 51, backlog: [])
    requests = record_page_requests
    open_board(project)
    page.execute_script(
      "document.querySelector(#{card("D49").to_json})" \
        ".focus({preventScroll: true})"
    )
    frames_passed
    expect(requests).to be_empty
    expect(count("done")).to eq(50)

    pw.keyboard.press("j")

    expect(settled(1) { requests.size }).to eq(1)
    expect(settled(51) { count("done") }).to eq(51)
    expect(settled(false) { loader?(project, "done") }).to be(false)
  end

  it "shows a failure with Retry, keeps the page, and retries", :js do
    project = seed(done: 60, backlog: [])
    attempts = []
    held = []
    pw.route(
      "**/board_columns/**",
      ->(route, _request) {
        attempts << route.request.url
        if attempts.size == 1
          route.fulfill(
            status: 500, contentType: "text/html", body: "<p>boom</p>"
          )
        else
          held << route
        end
      }
    )
    open_board(project)

    scroll_to_end("done")

    expect(settled("Couldn't load more Issues Retry") {
      failure_text(project, "done")
    }).to eq("Couldn't load more Issues Retry")
    expect(page).to have_current_path(project_path(project))
    expect(count("done")).to eq(50)
    expect(page.evaluate_script(<<~JS)).to be(true)
      document.getElementById(#{loader_id(project, "done").to_json})
        .getBoundingClientRect().height > 0
    JS

    click_retry(project, "done")

    expect(settled(1) { held.size }).to eq(1)
    expect(failure_text(project, "done")).to be_nil
    held.each(&:continue)
    expect(settled(60) { count("done") }).to eq(60)
    expect(loader?(project, "done")).to be(false)
    expect(page).to have_current_path(project_path(project))
  end

  it "shows a failure for a network error, and retries", :js do
    project = seed(done: 60, backlog: [])
    attempts = 0
    pw.route(
      "**/board_columns/**",
      ->(route, _request) {
        attempts += 1
        (attempts == 1) ? route.abort : route.continue
      }
    )
    open_board(project)

    scroll_to_end("done")

    expect(settled("Couldn't load more Issues Retry") {
      failure_text(project, "done")
    }).to eq("Couldn't load more Issues Retry")
    expect(page).to have_current_path(project_path(project))
    expect(count("done")).to eq(50)

    click_retry(project, "done")

    expect(settled(60) { count("done") }).to eq(60)
    expect(loader?(project, "done")).to be(false)
  end

  it "drops below the last loaded Card while the page request is held",
    :js do
    project = seed(done: 60)
    open_board(project)
    held = []
    pw.route(
      "**/board_columns/**", ->(route, _request) { held << route }
    )
    scroll_to_end("done")
    expect(settled(1) { held.size }).to eq(1)
    last = box(card("D49"))

    drag("Mover", last["x"] + 20, last["y"] + last["height"] + 8)

    expect(settled(true) { done_order(project).include?("Mover") }).to be(true)
    order = done_order(project)
    at = order.index("Mover")
    expect(order.values_at(at - 1, at + 1)).to eq(%w[D49 D50])
    held.each(&:continue)
    expect(settled(61) { count("done") }).to eq(61)
    expect(card_titles("done")).to eq(done_order(project))
    expect(card_titles("done").tally.values.uniq).to eq([1])
  end

  it "keeps a live update past the loaded Cards out of the column", :js,
    :real_cable do
    project = seed(done: 60, backlog: %w[X])
    count_refreshes
    x = Issue.find_by!(title: "X")
    create(:issue, user: project.user, project:, parent: x, title: "Kid")
    panel = "##{Issues::SubIssuesPanelComponent.panel_id(x)}"
    open_board(project)
    expect(page).to have_css("turbo-cable-stream-source[connected]")
    expect(page).to have_css(panel, visible: :all)
    x.reposition(target: Issue.find_by!(title: "D55"), side: "after",
      status: "done")
    Issues::Broadcaster.issue_changed(x)
    d10 = Issue.find_by!(title: "D10")
    d10.reposition(target: Issue.find_by!(title: "D56"), side: "after")
    Issues::Broadcaster.issue_changed(d10)

    expect(settled(false) { card_titles("done").include?("D10") })
      .to be(false)

    expect(card_titles("done")).not_to include("X")
    expect(card_titles("done").size).to eq(49)
    expect(refreshes).to eq(0)
    expect(page).to have_no_css(panel, visible: :all)

    scroll_to_end("done")

    expect(settled(61) { count("done") }).to eq(61)
    expect(card_titles("done").values_at(54, 55, 56, 57))
      .to eq(%w[D55 X D56 D10])
  end

  it "places a live update into a column that is fully loaded", :js,
    :real_cable do
    project = seed(done: 60, backlog: [])
    count_refreshes
    open_board(project)
    expect(page).to have_css("turbo-cable-stream-source[connected]")
    scroll_to_end("done")
    expect(settled(60) { count("done") }).to eq(60)
    expect(loader?(project, "done")).to be(false)
    d59 = Issue.find_by!(title: "D59")
    d59.update!(status: "cancelled")
    Issues::Broadcaster.issue_changed(d59)

    expect(settled(%w[D59]) { card_titles("cancelled") }).to eq(%w[D59])
    expect(count("done")).to eq(59)
    expect(refreshes).to eq(0)
  end

  it "refreshes the page when a fully loaded column misses the previous Card",
    :js, :real_cable do
    project = seed(done: 3, backlog: %w[X])
    count_refreshes
    open_board(project)
    expect(page).to have_css("turbo-cable-stream-source[connected]")
    expect(loader?(project, "done")).to be(false)
    unseen = project.issues.create!(
      title: "Unseen", status: "cancelled", user: project.user, number: 99,
      position: 99
    )
    x = Issue.find_by!(title: "X")
    x.reposition(target: unseen, side: "after", status: "cancelled")
    Issues::Broadcaster.issue_changed(x)

    expect(settled(1) { refreshes }).to eq(1)
    expect(settled(%w[Unseen X]) { card_titles("cancelled") })
      .to eq(%w[Unseen X])
  end

  it "drops a Card from below the target while the page request is held",
    :js do
    project = seed(done: 60)
    Issue.find_by!(title: "Mover").update_columns(position: 1_000)
    open_board(project)
    held = []
    pw.route(
      "**/board_columns/**", ->(route, _request) { held << route }
    )
    scroll_to_end("done")
    expect(settled(1) { held.size }).to eq(1)
    last = box(card("D49"))

    drag("Mover", last["x"] + 20, last["y"] + last["height"] + 8)

    expect(settled(true) { done_order(project).include?("Mover") }).to be(true)
    order = done_order(project)
    at = order.index("Mover")
    expect(order.values_at(at - 1, at + 1)).to eq(%w[D49 D50])
    held.each(&:continue)
    expect(settled(61) { count("done") }).to eq(61)
    expect(card_titles("done")).to eq(done_order(project))
  end

  it "loads from the column's top when every loaded Card has left", :js do
    project = seed(done: 60, backlog: [])
    open_board(project)
    last = Issue.find_by!(title: "D59")
    (0...50).each do |i|
      Issue.find_by!(title: "D#{i}")
        .reposition(target: last, side: "after", status: "backlog")
    end
    page.execute_script(<<~JS)
      document.querySelectorAll(
        #{"#{column("done")} [data-role=issue]".to_json}
      ).forEach((card) => card.remove())
    JS

    scroll_to_end("done")

    expect(settled(10) { count("done") }).to eq(10)
    expect(card_titles("done")).to eq((50...60).map { "D#{it}" })
  end

  it "loads the next page after the last loaded Card leaves the column",
    :js do
    project = seed(done: 60, backlog: [])
    open_board(project)
    d49 = Issue.find_by!(title: "D49")
    d49.reposition(
      target: Issue.find_by!(title: "D59"), side: "after", status: "backlog"
    )
    page.execute_script(
      "document.querySelector(#{card("D49").to_json}).remove()"
    )

    scroll_to_end("done")

    expect(settled(59) { count("done") }).to eq(59)
    expect(card_titles("done")).to eq(done_order(project))
  end

  it "keeps the column still when J moves between loaded Cards", :js do
    project = seed(done: 120, backlog: [])
    requests = record_page_requests
    open_board(project)
    page.execute_script(
      "document.querySelector(#{card("D0").to_json}).focus()"
    )

    pw.keyboard.press("j")

    expect(settled(true) { focused_text.end_with?("D1") }).to be(true)
    frames_passed
    expect(requests).to be_empty
    expect(count("done")).to eq(50)
  end

  it "adds the panels of a page's Cards to the Board", :js do
    project = seed(done: 60, backlog: [])
    parent = Issue.find_by!(title: "D55")
    create(:issue, user: project.user, project:, parent:, title: "Kid")
    open_board(project)

    scroll_to_end("done")

    expect(settled(60) { count("done") }).to eq(60)
    expect(page).to have_css(
      "##{Issues::SubIssuesPanelComponent.panel_id(parent)}", visible: :all
    )
  end

  it "shows an Issue once after it reopens and closes elsewhere", :js,
    :real_cable do
    project = seed(done: 60, backlog: [])
    open_board(project)
    expect(page).to have_css("turbo-cable-stream-source[connected]")
    d55 = Issue.find_by!(title: "D55")
    d55.update!(status: "backlog")
    Issues::Broadcaster.issue_changed(d55)
    d55.status = "done"
    d55.save_with_number
    Issues::Broadcaster.issue_changed(d55)
    expect(settled("D55") { card_titles("done").first }).to eq("D55")

    scroll_to_end("done")

    expect(settled(60) { count("done") }).to eq(60)
    expect(card_titles("done")).to eq(done_order(project))
  end

  it "shows a Card once when a live update places it during a page load",
    :js, :real_cable do
    project = seed(done: 60, backlog: %w[X])
    open_board(project)
    expect(page).to have_css("turbo-cable-stream-source[connected]")
    held = []
    pw.route("**/board_columns/**", ->(route, _request) { held << route })
    scroll_to_end("done")
    expect(settled(1) { held.size }).to eq(1)
    x = Issue.find_by!(title: "X")
    x.reposition(
      target: Issue.find_by!(title: "D49"), side: "after", status: "done"
    )
    Issues::Broadcaster.issue_changed(x)
    expect(settled(true) { card_titles("done").include?("X") }).to be(true)

    held.each(&:continue)

    expect(settled(61) { count("done") }).to eq(61)
    expect(card_titles("done").tally.values.uniq).to eq([1])
  end

  it "keeps a live update out of a column whose loader failed", :js,
    :real_cable do
    project = seed(done: 60, backlog: [])
    pw.route("**/board_columns/**", ->(route, _request) { route.abort })
    count_refreshes
    open_board(project)
    expect(page).to have_css("turbo-cable-stream-source[connected]")
    scroll_to_end("done")
    expect(settled("Couldn't load more Issues Retry") {
      failure_text(project, "done")
    }).to eq("Couldn't load more Issues Retry")
    d10 = Issue.find_by!(title: "D10")

    d10.reposition(target: Issue.find_by!(title: "D56"), side: "after")
    Issues::Broadcaster.issue_changed(d10)

    expect(settled(false) { card_titles("done").include?("D10") })
      .to be(false)
    expect(refreshes).to eq(0)
    expect(failure_text(project, "done"))
      .to eq("Couldn't load more Issues Retry")
  end
end

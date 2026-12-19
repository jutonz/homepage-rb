require "rails_helper"

RSpec.describe "Issue Board live updates", :js, :real_cable, type: :system do
  def column(status) = "[data-issue-board-target=column][data-status=#{status}]"

  def titles(status)
    all("#{column(status)} [data-role=issue]").map do
      it.text.squish.sub(/\AB-\d+ /, "")
    end
  end

  def expect_titles(status, expected)
    page.document.synchronize do
      actual = titles(status)
      next if actual == expected

      raise Capybara::ExpectationNotMet, "#{actual} != #{expected}"
    end
  end

  def card_id(issue) = Issues::IssueCardComponent.target_id(issue)

  def open_board(project)
    pw.add_init_script(script: <<~JS)
      window.refreshes = 0
      window.loads = 0
      window.streams = []
      document.addEventListener("turbo:before-stream-render", (event) => {
        window.streams.push(event.target.getAttribute("action"))
      })
      document.addEventListener("turbo:load", () => { window.loads += 1 })
      document.addEventListener("turbo:visit", (event) => {
        if (event.detail.action === "replace") window.refreshes += 1
      })
    JS
    visit(project_path(project))
    wait_for_stimulus("issue-board")
    expect(page).to have_css("turbo-cable-stream-source[connected]")
  end

  def refreshes = page.evaluate_script("window.refreshes")

  def loads = page.evaluate_script("window.loads")

  def streams = page.evaluate_script("window.streams")

  def expect_streams(count)
    page.document.synchronize do
      next if streams.size >= count

      raise Capybara::ExpectationNotMet, "#{streams.size} < #{count}"
    end
  end

  def expect_connected_after_load(loads_before)
    source = "turbo-cable-stream-source[connected]"
    page.document.synchronize do
      ready = page.evaluate_script(<<~JS)
        window.loads > #{loads_before} &&
          document.querySelector("#{source}") !== null
      JS
      next if ready

      raise Capybara::ExpectationNotMet, "no connection after the load"
    end
  end

  def expect_refreshes(count)
    page.document.synchronize(90) do
      next if refreshes == count

      raise Capybara::ExpectationNotMet, "#{refreshes} != #{count}"
    end
  end

  def expect_visit_completed
    page.document.synchronize do
      state = page.evaluate_script("Turbo.navigator.currentVisit?.state")
      next if state.nil? || state == "completed"

      raise Capybara::ExpectationNotMet, "visit is #{state}"
    end
  end

  def seed
    user = create(:user)
    project = create(:issues_project, user:, key: "B")
    issues = [
      ["A", :backlog], ["R1", :ready], ["B", :backlog],
      ["<b>&", :backlog], ["R2", :ready]
    ].reverse.map do |title, status|
      [title, create(:issue, user:, project:, title:, status:)]
    end.reverse.to_h
    login_as(user)
    [user, project, issues]
  end

  def change(issue, **attributes)
    issue.update!(**attributes)
    Issues::Broadcaster.issue_changed(issue)
  end

  def reorder(issue, target, side)
    issue.reposition(target:, side:)
    Issues::Broadcaster.issue_changed(issue)
  end

  it "moves a Card to the column of its new status" do
    _user, project, issues = seed
    open_board(project)
    expect_titles(:backlog, ["A", "B", "<b>&"])

    change(issues["B"], status: :ready)
    expect_titles(:ready, ["R1", "B", "R2"])
    expect_titles(:backlog, ["A", "<b>&"])

    change(issues["<b>&"], status: :ready)
    expect_titles(:ready, ["R1", "B", "<b>&", "R2"])
    expect(page).to have_css("#{column(:ready)} a", text: "<b>&")
    expect(page).to have_no_css("#{column(:ready)} b")

    change(issues["R1"], status: :done)
    expect_titles(:done, ["R1"])
    expect_titles(:ready, ["B", "<b>&", "R2"])
    expect(refreshes).to eq(0)
  end

  it "shows a Card first when no Card comes before it" do
    _user, project, issues = seed
    open_board(project)

    change(issues["A"], status: :ready)

    expect_titles(:ready, ["A", "R1", "R2"])
    expect_titles(:backlog, ["B", "<b>&"])
  end

  it "places a Card at its new position in its column" do
    _user, project, issues = seed
    open_board(project)
    expect_titles(:backlog, ["A", "B", "<b>&"])

    reorder(issues["A"], issues["B"], "after")
    expect_titles(:backlog, ["B", "A", "<b>&"])

    reorder(issues["<b>&"], issues["B"], "before")
    expect_titles(:backlog, ["<b>&", "B", "A"])

    reorder(issues["<b>&"], issues["A"], "after")
    expect_titles(:backlog, ["B", "A", "<b>&"])
    expect(refreshes).to eq(0)
  end

  it "ignores a Card of another Project" do
    user, project, issues = seed
    other = create(:issues_project, user:, key: "O")
    elsewhere = create(:issue, user:, project: other, title: "X")
    open_board(project)

    change(elsewhere, status: :ready)
    created = create(:issue, user:, project: other, title: "Y")
    Issues::Broadcaster.issue_changed(created)
    Issues::Broadcaster.issue_deleted(elsewhere) { elsewhere.destroy! }
    change(issues["B"], status: :ready)

    expect_streams(13)
    expect(streams.grep(/place_card|remove/)).to eq(
      %w[place_card place_card remove place_card]
    )
    expect_titles(:ready, ["R1", "B", "R2"])
    expect_titles(:backlog, ["A", "<b>&"])
    expect(page).to have_no_css("##{card_id(elsewhere)}")
    expect(page).to have_no_css("##{card_id(created)}")
    expect(Issue.exists?(elsewhere.id)).to be(false)
    expect(refreshes).to eq(0)
  end

  it "refreshes once when the Card cannot be placed" do
    user, project, issues = seed
    open_board(project)

    hidden = create(:issue, user:, project:, title: "Hidden")
    issues["A"].reposition(target: hidden, side: "after")
    Issues::Broadcaster.issue_changed(issues["A"])
    expect(page).to have_css("##{card_id(hidden)}")
    expect_titles(:backlog, ["Hidden", "A", "B", "<b>&"])
    expect(refreshes).to eq(1)

    issues["R1"].update_columns(status: "done")
    change(issues["B"], status: :done)
    expect_titles(:done, ["R1", "B"])
    expect(refreshes).to eq(2)

    page.execute_script(
      "document.getElementById(arguments[0]).remove()",
      Issues::BoardComponent.column_id(project, "in_review")
    )
    change(issues["R2"], status: :in_review)
    expect_titles(:in_review, ["R2"])
    expect(refreshes).to eq(3)
  end

  it "gives the new Card the focus of the Card it replaces" do
    _user, project, issues = seed
    open_board(project)
    page.execute_script(
      "const a = document.getElementById(arguments[0]);" \
        "a.dataset.replaced = 'old'; a.focus()",
      card_id(issues["A"])
    )

    change(issues["A"], title: "A2")

    expect(page).to have_css("##{card_id(issues["A"])}", text: "A2")
    focused = page.evaluate_script(
      "[document.activeElement.id, document.activeElement.dataset.replaced]"
    )
    expect(focused).to eq([card_id(issues["A"]), nil])
  end

  it "keeps focus on another Card when a Card is replaced" do
    _user, project, issues = seed
    open_board(project)
    page.execute_script(
      "document.getElementById(arguments[0]).focus()", card_id(issues["B"])
    )

    change(issues["A"], title: "A2")

    expect(page).to have_css("##{card_id(issues["A"])}", text: "A2")
    active = page.evaluate_script("document.activeElement.id")
    expect(active).to eq(card_id(issues["B"]))
  end

  it "refreshes once after each reconnect and shows the stored order" do
    user, project, issues = seed
    open_board(project)
    expect(refreshes).to eq(0)

    ActionCable.server.remote_connections.where(current_user: user)
      .disconnect(reconnect: true)
    expect(page).to have_no_css("turbo-cable-stream-source[connected]")
    issues["B"].update!(status: :ready)
    expect_refreshes(1)
    expect_titles(:ready, ["R1", "B", "R2"])
    expect_visit_completed

    ActionCable.server.remote_connections.where(current_user: user)
      .disconnect(reconnect: true)
    expect_refreshes(2)
  end

  it "does not refresh when the Board loads again after a visit away" do
    _user, project, issues = seed
    open_board(project)

    click_link("Projects")
    expect(page).to have_current_path(projects_path)
    loads_before = loads
    click_link(project.name)
    wait_for_stimulus("issue-board")
    expect_connected_after_load(loads_before)

    change(issues["B"], status: :ready)

    expect_titles(:ready, ["R1", "B", "R2"])
    expect(refreshes).to eq(0)
  end

  it "shows a created Card and drops a deleted one in the open Board" do
    _user, project, issues = seed
    board = page.current_window
    open_board(project)
    expect_titles(:ready, ["R1", "R2"])
    form = open_new_window
    within_window(form) { visit(new_project_issue_path(project)) }

    within_window(form) do
      select("Ready", from: "Status")
      fill_in("Title", with: "Fresh")
      click_button("Create Issue")
      expect(page).to have_content("Issue was successfully created.")
    end

    within_window(board) do
      expect_titles(:ready, ["Fresh", "R1", "R2"])
      expect_titles(:backlog, ["A", "B", "<b>&"])
      expect(refreshes).to eq(0)
    end
    within_window(form) do
      visit(issue_path(issues["B"]))
      accept_confirm { click_button("Delete") }
      expect(page).to have_content("Issue was successfully deleted.")
    end

    within_window(board) do
      expect_titles(:backlog, ["A", "<b>&"])
      expect_titles(:ready, ["Fresh", "R1", "R2"])
      expect(page).to have_no_css("##{card_id(issues["B"])}")
      expect(refreshes).to eq(0)
    end
  end

  it "shows a status change that an API token makes" do
    user, project, issues = seed
    open_board(project)
    token = create(:api_token, user:).token
    port = Capybara.current_session.server.port
    uri = URI("http://127.0.0.1:#{port}/api/issues/B-#{issues["B"].number}")

    response = Net::HTTP.start(uri.host, uri.port) do |http|
      http.patch(
        uri.path,
        {status: "done"}.to_json,
        "Authorization" => "Bearer #{token}",
        "Content-Type" => "application/json"
      )
    end

    expect(response.code).to eq("200")
    expect_titles(:done, ["B"])
    expect_titles(:backlog, ["A", "<b>&"])
    expect(refreshes).to eq(0)
  end
end

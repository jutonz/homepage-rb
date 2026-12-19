require "rails_helper"

RSpec.describe "Sub-issue progress live updates",
  :js, :real_cable, type: :system do
  def card(issue) = "[data-role=issue][data-issue-id='#{issue.id}']"

  def ring(issue) = "#{card(issue)} [data-role=sub-issue-progress]"

  def arc(issue) = "#{ring(issue)} [data-role=sub-issue-progress-arc]"

  def panel(issue) = "#sub_issues_panel_issue_#{issue.id}"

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

  def open_board(project)
    visit(project_path(project))
    wait_for_stimulus("card-panel")
    expect(page).to have_css("turbo-cable-stream-source[connected]")
  end

  def change(issue, **attributes)
    issue.update!(**attributes)
    Issues::Broadcaster.issue_changed(issue)
  end

  it "keeps an open panel open and anchored through every update" do
    user = create(:user)
    project = create(:issues_project, user:, key: "K")
    parent = create(:issue, user:, project:, title: "Parent")
    one = create(:issue, user:, project:, parent:, title: "One")
    two = create(:issue, user:, project:, parent:, title: "Two")
    login_as(user)
    open_board(project)
    find(ring(parent)).click
    expect(panel_open?(parent)).to be(true)
    pw.locator(card(parent)).focus
    page.execute_script(
      "document.querySelector(\"#{card(parent)}\").__kept = true"
    )

    change(one, status: :done, title: "One renamed")

    expect(page).to have_css(
      "#{panel(parent)} li", text: "One renamed", visible: :all
    )
    expect(find(arc(parent), visible: :all)["stroke-dasharray"])
      .to eq("18.85 37.699")
    expect(panel_open?(parent)).to be(true)
    kept_and_focused = page.evaluate_script(<<~JS)
      (() => {
        const node = document.querySelector("#{card(parent)}")
        return node.__kept === true && document.activeElement === node
      })()
    JS
    expect(kept_and_focused).to be(true)

    change(parent, status: :in_progress)

    expect(page).to have_css(
      "[data-status=in_progress] #{card(parent)}"
    )
    expect(panel_open?(parent)).to be(true)
    expect(panel_beside_card?(parent)).to be(true)

    change(two, status: :cancelled)

    expect(page).to have_css(
      "#{arc(parent)}[stroke-dasharray='37.699 37.699']", visible: :all
    )
    expect(panel_open?(parent)).to be(true)
  end

  it "adds and removes the ring as Sub-issues come and go" do
    user = create(:user)
    project = create(:issues_project, user:, key: "K")
    parent = create(:issue, user:, project:, title: "Parent")
    login_as(user)
    open_board(project)
    expect(page).to have_no_css(ring(parent))

    child = create(:issue, user:, project:, parent:, title: "Child")
    Issues::Broadcaster.issue_changed(child)

    expect(page).to have_css(ring(parent))
    expect(page).to have_css(panel(parent), visible: :all)
    Issues::Broadcaster.issue_deleted(child) { child.destroy! }
    expect(page).to have_no_css(ring(parent))
    expect(page).to have_no_css(panel(parent), visible: :all)
    expect(page).to have_css(card(parent))
  end
end

require "rails_helper"

RSpec.describe "Sub-issue progress", type: :system do
  def seed
    user = create(:user)
    project = create(:issues_project, user:, key: "K")
    blocker = create(:issue, user:, project:, title: "Blocker")
    parent = create(:issue, user:, project:, title: "Parent")
    create(:issues_link, source_issue: blocker, target_issue: parent)
    first = create(:issue, user:, project:, parent:, title: "First",
      status: :done)
    second = create(:issue, user:, project:, parent:, title: "Second",
      status: :cancelled)
    third = create(:issue, user:, project:, parent:, title: "Third")
    lone = create(:issue, user:, project:, title: "Lone")
    long = create(:issue, user:, project:, title: "Long " * 30)
    create(:issue, user:, project:, parent: long, title: "Part")
    login_as(user)
    {project:, parent:, lone:, long:, first:, second:, third:, blocker:}
  end

  def open_board(project)
    visit(project_path(project))
    wait_for_stimulus("card-panel")
  end

  def card(issue) = "[data-role=issue][data-issue-id='#{issue.id}']"

  def ring(issue) = "#{card(issue)} [data-role=sub-issue-progress]"

  def arc(issue) = "#{ring(issue)} [data-role=sub-issue-progress-arc]"

  def panel(issue) = "#sub_issues_panel_issue_#{issue.id}"

  def open_panels
    page.evaluate_script(<<~JS)
      [...document.querySelectorAll(
        "[data-card-panel-target~=panel]:popover-open"
      )].map((panel) => panel.id)
    JS
  end

  def hover(selector)
    x, y = center(box(selector))
    pw.mouse.move(x, y)
  end

  def move_to_empty_space = pw.mouse.move(5, 500)

  def active_text
    page.evaluate_script("document.activeElement.textContent").squish
  end

  def active_card_id
    page.evaluate_script(
      "document.activeElement.closest('[data-role=issue]')?.dataset.issueId"
    )
  end

  def style_of(selector, property)
    page.evaluate_script(
      "getComputedStyle(document.querySelector(\"#{selector}\"))" \
      "[\"#{property}\"]"
    )
  end

  def marks(issue)
    page.evaluate_script(<<~JS)
      [...document.querySelectorAll(
        "#{card(issue)} [data-role=blocked-indicator], " +
        "#{card(issue)} [data-role=sub-issue-progress], " +
        "#{card(issue)} span.text-fg-muted"
      )].map((el) => {
        const rect = el.getBoundingClientRect()
        return {left: rect.left, top: rect.top}
      })
    JS
  end

  def one_line?(marks)
    tops = marks.map { it["top"] }
    lefts = marks.map { it["left"] }
    tops.max - tops.min < 6 && lefts == lefts.sort
  end

  it "draws a 16px ring with the Blocked indicator and the identifier " \
    "on one line", :js do
    data = seed
    open_board(data[:project])

    expect(marks(data[:parent]).size).to eq(3)
    expect(one_line?(marks(data[:parent]))).to be(true)
    expect(box(ring(data[:parent]))).to include("width" => 16, "height" => 16)
    expect(page).to have_css(ring(data[:long]))
    expect(marks(data[:long]).size).to eq(2)
    expect(one_line?(marks(data[:long]))).to be(true)
    expect(find(ring(data[:parent])).text).to eq("")
    expect(page).to have_no_css(ring(data[:lone]))
    expect(page).to have_no_css(panel(data[:lone]), visible: :all)
    expect(pw.locator(card(data[:parent])).aria_snapshot).to include(
      'link "K-2 Parent, blocked by 1 open Issue, 2 of 3 Sub-issues closed"'
    )
    expect(page).to have_no_css("#{card(data[:parent])} [tabindex]")
  end

  it "colours the arc green on a grey track in light and dark themes",
    :js do
    data = seed
    open_board(data[:project])
    track = "#{ring(data[:parent])} circle.stroke-track"

    os_color_scheme("light")
    expect(style_of(arc(data[:parent]), "stroke"))
      .to eq(resolved_color("var(--color-green-600)"))
    expect(style_of(track, "stroke"))
      .to eq(resolved_color("var(--color-gray-200)"))

    os_color_scheme("dark")
    expect(style_of(arc(data[:parent]), "stroke"))
      .to eq(resolved_color("var(--color-green-400)"))
    expect(style_of(track, "stroke"))
      .to eq(resolved_color("var(--color-slate-600)"))
  end

  it "lists the Sub-issues on hover, keeps them into the panel and " \
    "pins them on a click", :js do
    data = seed
    open_board(data[:project])

    hover(ring(data[:parent]))

    expect(page).to have_css("#{panel(data[:parent])}:popover-open")
    expect(find(panel(data[:parent])).text.squish)
      .to start_with("K-2 Sub-issues 2 of 3 closed")
    expect(all("#{panel(data[:parent])} li a").map { it.text.squish })
      .to eq(["K-3 First", "K-4 Second", "K-5 Third"])
    decorations = %w[K-3 K-4 K-5].map do |identifier|
      page.evaluate_script(<<~JS)
        getComputedStyle(
          [...document.querySelectorAll("#{panel(data[:parent])} li a")]
            .find((a) => a.textContent.includes("#{identifier}"))
            .querySelector("span:last-child")
        ).textDecorationLine
      JS
    end
    expect(decorations).to eq(%w[line-through line-through none])
    hover("#{panel(data[:parent])} li a")
    sleep(0.3)
    expect(open_panels).to eq([panel(data[:parent]).delete("#")])
    move_to_empty_space
    expect(page).to have_no_css("#{panel(data[:parent])}:popover-open")
    find(ring(data[:parent])).click
    expect(page).to have_css("#{panel(data[:parent])}:popover-open")
    expect(page).to have_current_path(project_path(data[:project]))
    move_to_empty_space
    sleep(0.3)
    expect(open_panels).to eq([panel(data[:parent]).delete("#")])
    pw.locator("#{panel(data[:parent])} li a").last.click
    expect(page).to have_current_path(issue_path(data[:third]))
  end

  it "opens the panel on u for the focused or hovered Card only", :js do
    data = seed
    open_board(data[:project])
    pw.locator(card(data[:lone])).focus
    expect(active_card_id).to eq(data[:lone].id.to_s)

    page.send_keys("u")
    expect(open_panels).to eq([])
    pw.locator(card(data[:parent])).focus
    expect(active_card_id).to eq(data[:parent].id.to_s)
    page.send_keys([:shift, "u"])
    page.send_keys([modifier_key.downcase.to_sym, "u"])
    expect(open_panels).to eq([])

    page.send_keys("u")

    expect(page).to have_css("#{panel(data[:parent])}:popover-open")
    expect(active_text).to eq("K-3 First")
    page.send_keys("j")
    expect(active_text).to eq("K-4 Second")
    hover(card(data[:parent]))
    page.send_keys("u")
    expect(open_panels).to eq([panel(data[:parent]).delete("#")])
    expect(active_text).to eq("K-4 Second")
    page.send_keys("j")
    expect(active_text).to eq("K-5 Third")
    page.send_keys("j")
    expect(active_text).to eq("K-5 Third")
    page.send_keys("k", "k", "k")
    expect(active_text).to eq("K-3 First")
    page.send_keys(:escape)
    expect(page).to have_no_css("#{panel(data[:parent])}:popover-open")
    expect(active_card_id).to eq(data[:parent].id.to_s)
    page.send_keys("b")
    expect(page).to have_css("#blockers_issue_#{data[:parent].id}:popover-open")
    page.send_keys(:escape)
    page.evaluate_script("document.activeElement.blur()")
    hover(card(data[:long]))
    page.send_keys("u")
    expect(page).to have_css("#{panel(data[:long])}:popover-open")
    page.send_keys(:escape)
    expect(page).to have_no_css("#{panel(data[:long])}:popover-open")
    expect(active_card_id).to eq(data[:long].id.to_s)
  end

  it "opens the focused Card's panel on u over a Card with no ring",
    :js do
    data = seed
    open_board(data[:project])
    pw.locator(card(data[:parent])).focus
    hover(card(data[:lone]))

    page.send_keys("u")

    expect(open_panels).to eq([panel(data[:parent]).delete("#")])
  end

  it "ignores u in a text field", :js do
    data = seed
    open_board(data[:project])
    hover(card(data[:parent]))

    page.send_keys([modifier_key.downcase.to_sym, "k"])
    expect(page).to have_css("dialog[open] input")
    page.send_keys("u")

    expect(open_panels).to eq([])
    expect(find("dialog[open] input").value).to eq("u")
  end

  it "closes a pinned panel when a drag starts", :js do
    data = seed
    open_board(data[:project])
    find(ring(data[:parent])).click
    expect(page).to have_css("#{panel(data[:parent])}:popover-open")

    x, y = center(box(card(data[:lone])))
    pw.mouse.move(x, y)
    pw.mouse.down
    pw.mouse.move(x + 5, y + 5, steps: 5)
    pw.mouse.move(x + 300, y, steps: 20)
    pw.mouse.move(x + 300, y + 1, steps: 2)
    sleep(0.1)

    expect(open_panels).to eq([])
    pw.mouse.up
  end

  it "lists the U shortcut in the help dialog", :js do
    data = seed
    open_board(data[:project])

    page.send_keys("?")

    expect(page).to have_css("dialog[open]")
    expect(page).to have_css(
      "dialog[open] dd", text: "Show the Sub-issues of this Issue"
    )
  end
end

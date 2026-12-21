require "rails_helper"

RSpec.describe "Issues keyboard shortcuts", type: :system do
  def seed(infra_issues: 0)
    user = create(:user)
    infra = create(:issues_project, user:, name: "Infra", key: "INFRA")
    home = create(:issues_project, user:, name: "Homepage", key: "HOME")
    create_list(:issue, infra_issues, user:, project: infra)
    create(:issue, user:, project: home, title: "Fix login")
    login_as(user)
    {infra:, home:}
  end

  def ready(*controllers)
    wait_for_stimulus("keyboard-shortcuts")
    controllers.each { wait_for_stimulus(it) }
  end

  def open_issue_field
    find_field("Search Issues", exact: true)
  end

  def open_issue_dialog
    "dialog[open][aria-label='Open an Issue']"
  end

  def recent_rows
    "#{open_issue_dialog} [data-role=palette-result]"
  end

  def focused_text
    page.evaluate_script("document.activeElement.textContent").squish
  end

  def blur_focus
    page.execute_script("document.activeElement.blur()")
  end

  def record_visits
    page.execute_script(<<~JS)
      window.__visits = []
      if (!window.__visitsRecorder) {
        window.__visitsRecorder = true
        document.addEventListener("turbo:before-visit", (event) => {
          window.__visits.push(event.detail.url)
        })
      }
    JS
  end

  def visits
    page.evaluate_script("window.__visits")
  end

  def dialog_open?
    page.evaluate_script("!!document.querySelector('dialog[open]')")
  end

  def active_tag
    page.evaluate_script("document.activeElement.tagName")
  end

  it "opens the palette with Cmd K and focuses the field", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")

    page.send_keys([:meta, "k"])

    expect(page).to have_css("dialog[open][aria-label='Command palette']")
    expect(page.evaluate_script("document.activeElement.ariaLabel")).to eq(
      "Search Issues and Projects"
    )
    expect(page).to have_css(
      "[data-palette-action][data-active]", text: "Create Issue"
    )
    expect(page).to have_css("[data-palette-action]", count: 6)
  end

  it "opens the palette with Cmd K while Caps Lock is on", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")

    page.execute_script(<<~JS)
      document.body.dispatchEvent(new KeyboardEvent("keydown", {
        key: "K", metaKey: true, bubbles: true
      }))
    JS

    expect(page).to have_css("dialog[open][aria-label='Command palette']")
  end

  it "filters actions by label ignoring case and highlights the first", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys([:meta, "k"])

    palette_field.fill_in(with: "GO TO")

    labels = all("[data-palette-action]", visible: :visible).map(&:text)
    expect(labels.map { it.squish }).to eq(
      ["Go to Issues G I", "Go to Projects G P"]
    )
    expect(page).to have_css(
      "[data-palette-action][data-active]", text: "Go to Issues"
    )
    expect(page).to have_no_css("[data-palette-action]", text: "Create Issue")
  end

  it "searches Projects and Issues", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys([:meta, "k"])

    palette_field.fill_in(with: "login")

    expect(page).to have_css(
      "turbo-frame [data-role=palette-result]", text: "HOME-1 Fix login"
    )
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    expect(page).to have_no_css("[data-palette-action]", visible: :visible)
  end

  it "shows the empty message and ignores Enter with no result", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys([:meta, "k"])

    palette_field.fill_in(with: "zzzz")

    expect(page).to have_css(
      "[data-role=palette-empty]", text: 'No Issues or Projects match "zzzz"'
    )
    palette_field.send_keys(:enter)
    expect(page).to have_css("dialog[open]")
    expect(palette_field.value).to eq("zzzz")
    expect(page).to have_current_path(project_path(projects[:infra]))

    palette_field.fill_in(with: "   ")

    expect(page).to have_css("[data-palette-action]", count: 6)
    expect(page).to have_no_css("[data-role=palette-empty]")
  end

  it "moves the highlight with arrows and opens it with Enter", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys([:meta, "k"])
    palette_field.fill_in(with: "home")
    expect(page).to have_css(
      "turbo-frame [data-active]", text: "HOME Homepage"
    )

    palette_field.send_keys(:down)

    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    palette_field.send_keys(:down)
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    palette_field.send_keys(:up)
    expect(page).to have_css("[data-active]", text: "HOME Homepage")
    palette_field.send_keys(:up)
    expect(page).to have_css("[data-active]", text: "HOME Homepage")
    palette_field.send_keys(:down, :enter)
    expect(page).to have_css("h1", text: "HOME-1 Fix login")
    expect(page).to have_no_css("dialog[open]")
  end

  it "handles Ctrl J and K in the palette", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys([:meta, "k"])
    record_keydowns
    palette_field.fill_in(with: "home")
    expect(page).to have_css("[data-active]", text: "HOME Homepage")

    press_ignored_combos("j")

    expect(page).to have_css("[data-active]", text: "HOME Homepage")
    expect_ignored_keydowns("j")
    page.send_keys([:control, "j"])
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    press_ignored_combos("k")
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    expect_ignored_keydowns("k")
    page.send_keys(:home)
    page.send_keys([:control, "k"])
    expect(page).to have_css("[data-active]", text: "HOME Homepage")
    expect(palette_field.value).to eq("home")
    palette_field.send_keys([:control, "k"])
    expect(page).to have_css("[data-active]", text: "HOME Homepage")
    expect(page).to have_css("dialog[open]")
    palette_field.send_keys([:control, "j"])
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    palette_field.send_keys([:control, "j"])
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    palette_field.send_keys([:control, "k"])
    expect(page).to have_css("[data-active]", text: "HOME Homepage")
    page.send_keys(:end)
    page.send_keys([:shift, "j"])
    expect(palette_field.value).to eq("homeJ")
    expect(keydowns_for("J").last).to eq(["J", "shift", false])
    palette_field.fill_in(with: "zzzz")
    expect(page).to have_css("[data-role=palette-empty]")
    page.send_keys([:control, "j"], [:control, "k"])
    expect(keydowns_for("j", "k").last(2)).to eq(
      [["j", "ctrl", true], ["k", "ctrl", true]]
    )
    expect(page).to have_css("dialog[open]")
    expect(palette_field.value).to eq("zzzz")
    expect(page).to have_current_path(project_path(projects[:infra]))
    expect(page_errors).to eq([])
    palette_field.fill_in(with: "home")
    expect(page).to have_css("[data-active]", text: "HOME Homepage")
    palette_field.send_keys([:control, "j"], :enter)
    expect(page).to have_css("h1", text: "HOME-1 Fix login")
    expect(page).to have_no_css("dialog[open]")
  end

  it "handles Ctrl N and P in the palette", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys([:meta, "k"])
    record_keydowns
    labels = page.all("[data-palette-action]", visible: :visible)
      .map { it["data-palette-action"] }
    expect(page).to have_css("[data-active]", text: labels[0])

    press_ignored_combos("n")

    expect(page).to have_css("[data-active]", text: labels[0])
    expect_ignored_keydowns("n")
    page.send_keys([:control, "n"])
    expect(page).to have_css("[data-active]", text: labels[1])
    expect(keydowns_for("n").last).to eq(["n", "ctrl", true])
    press_ignored_combos("p")
    expect(page).to have_css("[data-active]", text: labels[1])
    expect_ignored_keydowns("p")
    page.send_keys([:control, "p"])
    expect(page).to have_css("[data-active]", text: labels[0])
    expect(keydowns_for("p").last).to eq(["p", "ctrl", true])
    page.send_keys([:control, "p"])
    expect(page).to have_css("[data-active]", text: labels[0])
    page.send_keys(*Array.new(labels.size) { [:control, "n"] })
    expect(page).to have_css("[data-active]", text: labels.last)
    expect(page).to have_css("dialog[open]")
    expect(page_errors).to eq([])
  end

  it "keeps a moved highlight when the results frame loads", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys([:meta, "k"])
    palette_field.fill_in(with: "go to")
    expect(page).to have_css(
      "[data-active]", text: "Go to Issues"
    )

    palette_field.send_keys(:down)

    expect(page).to have_css(
      "[data-active]", text: "Go to Projects"
    )
    expect(page).to have_css(
      "turbo-frame#command_palette_results[complete]", visible: :all
    )
    expect(page).to have_css(
      "[data-active]", text: "Go to Projects"
    )
    expect(page).to have_no_css("[data-active]", text: "Go to Issues")
  end

  it "opens a clicked result and an action with Enter", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys([:meta, "k"])
    palette_field.fill_in(with: "homepage")

    find("turbo-frame [data-role=palette-result]", text: "HOME Homepage").click

    expect(page).to have_css("h1", text: "Homepage")
    expect(page).to have_current_path(project_path(projects[:home]))
    ready("command-palette")
    page.send_keys([:meta, "k"])
    palette_field.fill_in(with: "go to proj")
    palette_field.send_keys(:enter)
    expect(page).to have_current_path(projects_path)
  end

  it "clears the palette on close and survives a same page result", :js do
    projects = seed(infra_issues: 1)
    visit(project_path(projects[:infra]))
    ready("command-palette", "issue-board")
    page.send_keys([:meta, "k"])
    palette_field.fill_in(with: "infra")
    expect(page).to have_css("turbo-frame [data-role=palette-result]")

    palette_field.send_keys(:escape)

    expect(page).to have_no_css("dialog[open]")
    page.send_keys([:meta, "k"])
    expect(page).to have_field("Search Issues and Projects", with: "")
    expect(page).to have_css("[data-palette-action]", count: 6)
    expect(page).to have_no_css("turbo-frame [data-role=palette-result]")
    palette_field.fill_in(with: "go to issues")
    palette_field.send_keys(:enter)
    expect(page).to have_no_css("dialog[open]")
    page.send_keys("j")
    expect(focused_text).to include("INFRA-1")
  end

  it "opens the new Issue page of the page's project with C", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready

    page.send_keys("c")

    expect(page).to have_css("h1", text: "New Issue")
    expect(page).to have_current_path(
      new_project_issue_path(projects[:infra])
    )
  end

  it "does nothing with C on a page with no project", :js do
    seed
    visit(projects_path)
    ready
    record_visits

    page.send_keys("c")

    expect(page).to have_current_path(projects_path)
    expect(visits).to eq([])
    expect(dialog_open?).to be(false)
  end

  it "goes to Issues with G I and expires a lone G", :js do
    projects = seed
    home_path = project_path(projects[:home])
    playwright.clock.install
    visit(issue_path(projects[:home].issues.first))
    ready

    page.send_keys("g")
    page.send_keys("i")

    expect(page).to have_current_path(home_path)
    ready
    record_visits
    page.send_keys("g")
    playwright.clock.fast_forward(1200)
    page.send_keys("p")
    expect(visits).to eq([])
  end

  it "accepts P 0.8 seconds after G", :js do
    projects = seed
    playwright.clock.install
    visit(project_path(projects[:infra]))
    ready

    page.send_keys("g")
    playwright.clock.fast_forward(800)
    page.send_keys("p")

    expect(page).to have_current_path(projects_path)
  end

  it "ends a G sequence on J without moving the Board focus", :js do
    projects = seed(infra_issues: 1)
    visit(project_path(projects[:infra]))
    ready("issue-board")
    record_visits

    page.send_keys("g", "j", "p")

    expect(visits).to eq([])
    expect(active_tag).to eq("BODY")
    page.send_keys("g", "p")
    expect(page).to have_current_path(projects_path)
  end

  it "ignores keys with a modifier but accepts Caps Lock letters", :js do
    projects = seed(infra_issues: 1)
    visit(project_path(projects[:infra]))
    ready("issue-board")
    record_visits

    page.send_keys([:meta, "c"])
    page.send_keys([:control, "c"])
    page.send_keys([:alt, "c"])
    page.send_keys([:shift, "c"])
    page.send_keys([:shift, "g"], "p")
    page.send_keys([:shift, "j"])
    page.send_keys([:shift, "k"])
    page.send_keys([:meta, :alt, "k"])
    page.send_keys([:meta, :shift, "k"])

    expect(visits).to eq([])
    expect(active_tag).to eq("BODY")
    expect(dialog_open?).to be(false)
    page.send_keys("C")
    expect(page).to have_css("h1", text: "New Issue")
  end

  it "keeps a pending G through a modifier chord", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready
    page.execute_script(<<~JS)
      window.__prevented = []
      window.addEventListener("keydown", (event) => {
        window.__prevented.push([event.key, event.defaultPrevented])
      })
    JS

    page.send_keys("g")
    page.send_keys([:meta, "c"])
    prevented = page.evaluate_script("window.__prevented")

    expect(prevented.drop(1).map(&:last)).to eq([false, false])
    page.send_keys("p")
    expect(page).to have_current_path(projects_path)
  end

  it "stops the browser's own Ctrl K and Cmd K", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.execute_script(<<~JS)
      window.__prevented = []
      window.addEventListener("keydown", (event) => {
        window.__prevented.push([event.key, event.defaultPrevented])
      })
    JS

    page.send_keys([:control, "k"])

    expect(page).to have_css("dialog[open]")
    expect(page.evaluate_script("window.__prevented").last).to eq(
      ["k", true]
    )
  end

  it "ignores keys sent during text composition", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready
    record_visits
    dispatch = ->(composing) {
      page.execute_script(<<~JS)
        document.body.dispatchEvent(new KeyboardEvent("keydown", {
          key: "c", isComposing: #{composing}, bubbles: true
        }))
      JS
    }

    dispatch.call(true)

    expect(visits).to eq([])
    dispatch.call(false)
    expect(page).to have_css("h1", text: "New Issue")
  end

  it "moves focus through the Board with J and K", :js do
    projects = seed(infra_issues: 3)
    visit(project_path(projects[:infra]))
    ready("issue-board")

    page.send_keys("k")
    expect(focused_text).to include("INFRA-3")
    page.send_keys("j", "j")
    expect(focused_text).to include("INFRA-1")
    page.send_keys("k")
    expect(focused_text).to include("INFRA-2")
    page.send_keys(*(["j"] * 5))
    expect(focused_text).to include("INFRA-1")
    page.send_keys(*(["k"] * 5))
    expect(focused_text).to include("INFRA-3")
    page.send_keys(:enter)
    expect(page).to have_css("h1", text: "INFRA-3")
  end

  it "does nothing for J and K on a Project with no Issues", :js do
    projects = seed
    empty = create(:issues_project, user: projects[:infra].user)
    visit(project_path(empty))
    ready("issue-board")
    page.send_keys("j", "k")
    expect(page.evaluate_script("document.activeElement.tagName")).to eq(
      "BODY"
    )
  end

  it "opens the Shortcut help at its top on a narrow screen", :js do
    projects = seed(infra_issues: 1)
    page.driver.with_playwright_page do |playwright|
      playwright.viewport_size = {width: 420, height: 600}
    end
    visit(project_path(projects[:infra]))
    ready("issue-board")

    page.send_keys("?")

    expect(page).to have_css("dialog[open] #page_shortcuts_heading")
    expect(page.evaluate_script(
      "document.querySelector('dialog[open]').scrollTop"
    )).to eq(0)
  end

  it "shows the shortcuts overlay and blocks keys behind it", :js do
    projects = seed(infra_issues: 1)
    visit(project_path(projects[:infra]))
    ready("issue-board")

    page.send_keys("?")

    expect(page).to have_css(
      "dialog[open][aria-label='Keyboard shortcuts']", text: "Close"
    )
    record_visits
    page.send_keys("j", "c", "g", "p")
    page.send_keys([:meta, "k"])
    expect(visits).to eq([])
    expect(page).to have_no_css("dialog[aria-label='Command palette'][open]")
    expect(page.evaluate_script("document.activeElement.tagName")).not_to eq(
      "A"
    )
    page.send_keys(:escape)
    expect(page).to have_no_css("dialog[open]")
    page.send_keys("?")
    click_button("Close")
    expect(page).to have_no_css("dialog[open]")
    page.send_keys("j")
    expect(focused_text).to include("INFRA-1")
  end

  it "types into text fields instead of triggering shortcuts", :js do
    projects = seed
    visit(new_project_issue_path(projects[:infra]))
    ready
    record_visits

    page.send_keys("c", "g", "i", "p", "j", "k", "?")
    page.send_keys([:meta, "k"])
    page.send_keys([:control, "k"])

    expect(visits).to eq([])
    expect(find_field("Title").value).to eq("cgipjk?")
    expect(page).to have_no_css("dialog[open]")
    expect(page).to have_css("h1", text: "New Issue")
    blur_focus
    page.execute_script("document.querySelector('#issue_status').focus()")
    page.send_keys("g", "p")
    expect(visits).to eq([])
    expect(page).to have_css("h1", text: "New Issue")
    find("#issue_description").click
    page.send_keys("c", "?", "g", "i")
    page.send_keys([:meta, "k"])
    expect(find_field("Description").value).to eq("c?gi")
    expect(visits).to eq([])
    expect(page).to have_no_css("dialog[open]")
    blur_focus
    page.send_keys("?")
    expect(page).to have_css("dialog[open]")
  end

  it "types into the palette search without triggering shortcuts", :js do
    projects = seed(infra_issues: 1)
    visit(project_path(projects[:infra]))
    ready("command-palette", "issue-board")
    page.send_keys([:meta, "k"])

    record_visits
    page.send_keys("cj")

    expect(palette_field.value).to eq("cj")
    expect(visits).to eq([])
    expect(active_tag).to eq("INPUT")
  end

  it "ignores Enter for results of an earlier query", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys([:meta, "k"])
    palette_field.fill_in(with: "infra")
    expect(page).to have_css("turbo-frame [data-role=palette-result]")
    record_visits

    page.execute_script(<<~JS)
      const input = document.querySelector(
        "[data-command-palette-target=query]"
      )
      input.value = "infrazz"
      input.dispatchEvent(new Event("input", {bubbles: true}))
      input.dispatchEvent(new KeyboardEvent("keydown", {
        key: "Enter", bubbles: true, cancelable: true
      }))
    JS

    expect(page).to have_css(
      "[data-role=palette-empty]", text: 'No Issues or Projects match "infrazz"'
    )
    expect(visits).to eq([])
    expect(page).to have_css("dialog[open]")
    palette_field.fill_in(with: "infra")
    expect(page).to have_css("turbo-frame [data-role=palette-result]")
  end

  it "sends no search for a palette closed during a pending search", :js do
    projects = seed
    playwright.clock.install
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys([:meta, "k"])
    page.execute_script(<<~JS)
      window.__fetches = []
      document.addEventListener("turbo:before-fetch-request", (event) => {
        window.__fetches.push(event.detail.url.toString())
      })
      const input = document.querySelector(
        "[data-command-palette-target=query]"
      )
      input.value = "infra"
      input.dispatchEvent(new Event("input", {bubbles: true}))
      input.closest("dialog").close()
    JS
    expect(page).to have_field(
      "Search Issues and Projects", with: "", visible: :all
    )
    playwright.clock.run_for(100)

    expect(page.evaluate_script("window.__fetches")).to eq([])
    page.send_keys([:meta, "k"])
    expect(page).to have_no_css("turbo-frame [data-role=palette-result]")
    palette_field.fill_in(with: "infra")
    playwright.clock.run_for(50)
    expect(page).to have_css("turbo-frame [data-role=palette-result]")
    expect(page.evaluate_script("window.__fetches").size).to eq(1)
  end

  it "shows nothing for a search that answers after the palette closes", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    held_searches = Queue.new
    page.driver.with_playwright_page do |playwright|
      playwright.route(/palette_search\?query=infra$/, ->(route, _request) {
        held_searches << route
      })
      playwright.keyboard.press("Meta+KeyK")
      playwright.keyboard.type("infra")
      late_search = held_searches.pop(timeout: 5) ||
        raise("No search request reached the route")
      playwright.keyboard.press("Escape")
      late_search.continue
      late_search.request.response
      playwright.keyboard.press("Meta+KeyK")
    end

    expect(page).to have_field("Search Issues and Projects", with: "")
    expect(page).to have_css("[data-palette-action]", count: 6)
    rows = page.evaluate_script(
      "document.querySelectorAll('turbo-frame [data-role=palette-result]')" \
      ".length"
    )
    expect(rows).to eq(0)
    page.driver.with_playwright_page do |playwright|
      playwright.unroute(/palette_search\?query=infra$/)
    end
    visit(projects_path)
  end

  it "drops a palette reply for an earlier query during a later key", :js do
    projects = seed
    playwright.clock.install
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys([:meta, "k"])
    page.execute_script(<<~JS)
      window.__renders = []
      document.addEventListener("turbo:frame-render", (event) => {
        const src = event.target.getAttribute("src") || ""
        window.__renders.push(new URL(src, location.origin).searchParams
          .get("query"))
      })
    JS
    held = Queue.new
    page.driver.with_playwright_page do |playwright|
      playwright.route(/palette_search\?query=inf$/, ->(route, _request) {
        held << route
      })
      playwright.keyboard.type("inf")
      playwright.clock.run_for(50)
      late = held.pop(timeout: 5) ||
        raise("No search request reached the route")
      playwright.expect_event("requestfailed") do
        playwright.evaluate(<<~JS)
          () => {
            const input = document.querySelector(
              "[data-command-palette-target=query]"
            )
            input.value = "infr"
            input.dispatchEvent(new Event("input", {bubbles: true}))
          }
        JS
      end
      late.continue
      playwright.clock.run_for(50)
    end

    expect(page).to have_css("turbo-frame [data-role=palette-result]")
    expect(page).to have_css(
      "turbo-frame#command_palette_results[complete]", visible: :all
    )
    expect(page.evaluate_script("window.__renders")).to eq(["infr"])
    page.driver.with_playwright_page do |playwright|
      playwright.unroute(/palette_search\?query=inf$/)
    end
  end

  it "opens the Open an Issue modal with O I on a Board", :js do
    projects = seed(infra_issues: 8)
    visit(project_path(projects[:infra]))
    ready("command-palette")

    page.send_keys("o", "i")

    expect(page).to have_css(open_issue_dialog)
    expect(page.evaluate_script("document.activeElement.ariaLabel")).to eq(
      "Search Issues"
    )
    expect(page).to have_css("#{open_issue_dialog} h4", text: "Recent")
    expect(page).to have_css(recent_rows, count: 8)
    expect(page).to have_no_content("No Issues match")
  end

  it "lists Recent Issues and moves the active row with the keys", :js do
    projects = seed(infra_issues: 8)
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.execute_script(<<~JS)
      window.__fetches = []
      document.addEventListener("turbo:before-fetch-request", (event) => {
        window.__fetches.push(event.detail.url.toString())
      })
    JS

    page.send_keys("o", "i")

    expect(page).to have_css("#{open_issue_dialog} h4", text: "Recent")
    expect(page).to have_css(recent_rows, count: 8)
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    expect(page).to have_css("#{recent_rows} time", count: 8)
    expect(page.evaluate_script("window.__fetches").size).to eq(1)
    expect(page.evaluate_script("window.__fetches").first).to end_with(
      "query="
    )
    open_issue_field.send_keys(:up, [:control, "k"])
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    open_issue_field.send_keys(:down)
    expect(page).to have_css("[data-active]", text: "INFRA-8")
    open_issue_field.send_keys([:control, "j"])
    expect(page).to have_css("[data-active]", text: "INFRA-7")
    open_issue_field.send_keys(:down, :down, :down, :down, :down)
    expect(page).to have_css("[data-active]", text: "INFRA-2")
    open_issue_field.send_keys(:down, [:control, "j"])
    expect(page).to have_css("[data-active]", text: "INFRA-2")
    open_issue_field.send_keys(:up, :up, :up, :up, :up, :up, :up, :up)
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    open_issue_field.send_keys(:enter)
    expect(page).to have_css("h1", text: "HOME-1 Fix login")
  end

  it "opens a clicked Recent Issue", :js do
    projects = seed(infra_issues: 8)
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys("o", "i")
    expect(page).to have_css(recent_rows, count: 8)

    find(recent_rows, text: "INFRA-8").click

    expect(page).to have_current_path(
      issue_path(projects[:infra].issues.find_by!(number: 8))
    )
  end

  it "shows a changed Issue first, closed ones included, on reopen", :js do
    projects = seed(infra_issues: 8)
    infra = projects[:infra]
    visit(project_path(infra))
    ready("command-palette")
    page.send_keys("o", "i")
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    open_issue_field.send_keys(:escape)
    expect(page).to have_no_css("dialog[open]")
    expect(page).to have_no_css("#open_issue_results a", visible: :all)

    infra.issues.find_by!(number: 5).update!(status: :done)
    page.send_keys("o", "i")

    expect(page).to have_css("[data-active]", text: "INFRA-5")
    expect(page).to have_css(recent_rows, count: 8)
    expect(all(recent_rows)[1].text).to include("HOME-1 Fix login")
    expect(page).to have_no_css(recent_rows, text: "INFRA-1 ")
  end

  it "swaps the Recent list for search and back as the user types", :js do
    projects = seed(infra_issues: 9)
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys("o", "i")
    expect(page).to have_css("#{open_issue_dialog} h4", text: "Recent")

    open_issue_field.fill_in(with: "login")
    expect(page).to have_no_css("#{open_issue_dialog} h4")
    expect(page).to have_css(recent_rows, count: 1)
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    open_issue_field.fill_in(with: "zzzz")
    expect(page).to have_css("#{open_issue_dialog} p", text: "No Issues match")
    expect(page).to have_no_css("#{open_issue_dialog} h4")
    expect(page).to have_no_css(recent_rows)
    open_issue_field.fill_in(with: "infra")
    expect(page).to have_css(recent_rows, count: 8)
    expect(page).to have_css("[data-active]", text: "INFRA-9")
    open_issue_field.send_keys(:down, :down)
    expect(page).to have_css("[data-active]", text: "INFRA-7")
    open_issue_field.fill_in(with: "")

    expect(page).to have_css("#{open_issue_dialog} h4", text: "Recent")
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    expect(page).to have_css(recent_rows, count: 8)
  end

  it "shows the Recent list after a key typed and deleted at once", :js do
    projects = seed(infra_issues: 8)
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys("o", "i")
    expect(page).to have_css("#{open_issue_dialog} h4", text: "Recent")

    page.execute_script(<<~JS)
      const input = document.querySelector(
        "dialog[aria-label='Open an Issue'] input"
      )
      input.value = "x"
      input.dispatchEvent(new Event("input", {bubbles: true}))
      input.value = ""
      input.dispatchEvent(new Event("input", {bubbles: true}))
    JS

    expect(page).to have_css("#{open_issue_dialog} h4", text: "Recent")
    expect(page).to have_css(recent_rows, count: 8)
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
  end

  it "shows nothing when the user has no Issues", :js do
    user = create(:user)
    project = create(:issues_project, user:)
    login_as(user)
    visit(project_path(project))
    ready("command-palette")
    page.execute_script(<<~JS)
      window.__loads = 0
      document.addEventListener("turbo:frame-load", () => window.__loads++)
    JS

    page.send_keys("o", "i")

    expect(page).to have_css(
      "turbo-frame#open_issue_results[complete]", visible: :all
    )
    expect(page.evaluate_script("window.__loads")).to eq(1)
    expect(page).to have_no_css("#{open_issue_dialog} h4")
    expect(page).to have_no_css(recent_rows)
    expect(page).to have_no_content("No Issues match")
  end

  it "drops a Recent reply that lands after the modal closes", :js do
    projects = seed(infra_issues: 8)
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.execute_script(<<~JS)
      window.__fetches = 0
      document.addEventListener("turbo:before-fetch-request", () => {
        window.__fetches++
      })
    JS
    held = Queue.new
    page.driver.with_playwright_page do |playwright|
      playwright.route("**/open_issue_search**", ->(route, _request) {
        held << route
      })
      playwright.keyboard.type("oi")
      late = held.pop(timeout: 5) ||
        raise("No search request reached the route")
      playwright.expect_event("requestfailed") do
        playwright.keyboard.press("Escape")
      end
      late.continue
    end

    expect(page).to have_no_css("dialog[open]")
    expect(page.evaluate_script("window.__fetches")).to eq(1)
    expect(
      page.evaluate_script(
        "document.querySelectorAll('#open_issue_results a').length"
      )
    ).to eq(0)
    page.driver.with_playwright_page do |playwright|
      playwright.unroute("**/open_issue_search**")
    end
    page.send_keys("o", "i")
    expect(page).to have_css("#{open_issue_dialog} h4", text: "Recent")
    expect(page).to have_css(recent_rows, count: 8)
    expect(page.evaluate_script("window.__fetches")).to eq(2)
  end

  def record_open_issue_renders
    page.execute_script(<<~JS)
      window.__renders = []
      document.addEventListener("turbo:frame-render", () => {
        const input = document.querySelector(
          "dialog[aria-label='Open an Issue'] input"
        )
        const frame = document.getElementById("open_issue_results")
        window.__renders.push(
          (frame.querySelector("h4") ? "recent:" : "search:") + input.value
        )
      })
    JS
  end

  it "never renders a Recent reply that lands while the user types", :js do
    projects = seed
    playwright.clock.install
    visit(project_path(projects[:infra]))
    ready("command-palette")
    record_open_issue_renders
    held = Queue.new
    page.driver.with_playwright_page do |playwright|
      playwright.route(/open_issue_search\?query=$/, ->(route, _request) {
        held << route
      })
      playwright.keyboard.type("oi")
      late = held.pop(timeout: 5) ||
        raise("No search request reached the route")
      playwright.expect_event("requestfailed") do
        playwright.evaluate(<<~JS)
          () => {
            const input = document.querySelector(
              "dialog[aria-label='Open an Issue'] input"
            )
            input.value = "login"
            input.dispatchEvent(new Event("input", {bubbles: true}))
          }
        JS
      end
      late.continue
      playwright.clock.run_for(50)
    end

    expect(page).to have_css(recent_rows, count: 1, text: "HOME-1 Fix login")
    expect(page).to have_css(
      "turbo-frame#open_issue_results[complete]", visible: :all
    )
    expect(page).to have_no_css("#{open_issue_dialog} h4")
    expect(page.evaluate_script("window.__renders")).to eq(["search:login"])
    page.driver.with_playwright_page do |playwright|
      playwright.unroute(/open_issue_search\?query=$/)
    end
  end

  it "keeps search results when the Recent reply would land after", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    record_open_issue_renders
    held = Queue.new
    page.driver.with_playwright_page do |playwright|
      playwright.route(/open_issue_search\?query=$/, ->(route, _request) {
        held << route
      })
      playwright.keyboard.type("oi")
      late = held.pop(timeout: 5) ||
        raise("No search request reached the route")
      playwright.expect_event("requestfailed") do
        playwright.keyboard.type("login")
      end
      late.continue
    end

    expect(page).to have_css(recent_rows, count: 1, text: "HOME-1 Fix login")
    expect(page).to have_css(
      "turbo-frame#open_issue_results[complete]", visible: :all
    )
    expect(page).to have_no_css("#{open_issue_dialog} h4")
    expect(page.evaluate_script("window.__renders")).to eq(["search:login"])
    page.driver.with_playwright_page do |playwright|
      playwright.unroute(/open_issue_search\?query=$/)
    end
  end

  it "never renders a Recent reply that arrived before the first key", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.execute_script(<<~JS)
      window.__shown = []
      const input = document.querySelector(
        "dialog[aria-label='Open an Issue'] input"
      )
      const frame = document.getElementById("open_issue_results")
      window.addEventListener("turbo:before-frame-render", () => {
        input.value = "login"
        input.dispatchEvent(new Event("input", {bubbles: true}))
      }, {once: true})
      new MutationObserver(() => {
        if (frame.querySelector("a")) {
          window.__shown.push(
            (frame.querySelector("h4") ? "recent:" : "search:") + input.value
          )
        }
      }).observe(frame, {childList: true, subtree: true})
    JS

    page.send_keys("o", "i")

    expect(page).to have_css(recent_rows, count: 1)
    expect(page).to have_no_css("#{open_issue_dialog} h4")
    expect(page.evaluate_script("window.__shown").uniq).to eq(["search:login"])
  end

  it "keeps long titles on one line with the time at the right", :js do
    projects = seed(infra_issues: 8)
    projects[:home].issues.first.update!(
      title: "<b>bold</b> #{"very long title " * 12}"
    )
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys("o", "i")
    expect(page).to have_css(recent_rows, count: 8)
    expect(page).to have_css(recent_rows, text: "<b>bold</b>")

    measures = lambda do
      page.evaluate_script(<<~JS)
        [...document.querySelectorAll("#open_issue_results a")].map((a) => [
          Math.round(a.getBoundingClientRect().height),
          Math.round(a.querySelector("time").getBoundingClientRect().right)
        ])
      JS
    end
    desktop = measures.call
    page.driver.with_playwright_page do |playwright|
      playwright.viewport_size = {width: 375, height: 800}
    end
    phone = measures.call

    expect(page).to have_no_css("#{recent_rows} b")
    expect(desktop.map(&:first).uniq.size).to eq(1)
    expect(desktop.map(&:last).uniq.size).to eq(1)
    expect(phone.map(&:first).uniq.size).to eq(1)
    expect(phone.map(&:last).uniq.size).to eq(1)
  end

  it "shows the Recent list again for a query of only spaces", :js do
    projects = seed(infra_issues: 8)
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys("o", "i")
    expect(page).to have_css(recent_rows, count: 8)
    page.execute_script(<<~JS)
      document.body.dataset.frameLoads = 0
      document.addEventListener("turbo:frame-load", () => {
        document.body.dataset.frameLoads =
          Number(document.body.dataset.frameLoads) + 1
      })
    JS

    open_issue_field.fill_in(with: "login")
    expect(page).to have_css("body[data-frame-loads='1']")
    expect(page).to have_css(recent_rows, count: 1)
    open_issue_field.fill_in(with: "   ")

    expect(page).to have_css("body[data-frame-loads='2']")
    expect(page).to have_css("#{open_issue_dialog} h4", text: "Recent")
    expect(page).to have_css(recent_rows, count: 8)
    expect(page).to have_no_content("No Issues match")
  end

  it "opens the modal on an Issue page and the Projects index", :js do
    projects = seed(infra_issues: 8)
    visit(issue_path(projects[:home].issues.first))
    ready("command-palette")

    page.send_keys("o", "i")

    expect(page).to have_css("#{open_issue_dialog} h4", text: "Recent")
    expect(page).to have_css(recent_rows, count: 8)
    visit(projects_path)
    ready("command-palette")
    page.send_keys("o", "i")
    expect(page).to have_css("#{open_issue_dialog} h4", text: "Recent")
    expect(page).to have_css(recent_rows, count: 8)
  end

  it "ignores O I in a text field or under another dialog", :js do
    projects = seed
    visit(new_project_issue_path(projects[:infra]))
    ready("command-palette")

    page.send_keys("o", "i")

    expect(find_field("Title").value).to eq("oi")
    expect(page).to have_no_css("dialog[open]")
    blur_focus
    page.send_keys("?")
    page.send_keys("o", "i")
    expect(page).to have_no_css(open_issue_dialog)
    expect(page).to have_css("dialog[open][aria-label='Keyboard shortcuts']")
  end

  it "opens the modal with O then Shift I but not Shift O then I", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    record_visits

    page.send_keys("o", [:shift, "i"])

    expect(page).to have_css(open_issue_dialog)
    page.send_keys(:escape)
    expect(page).to have_no_css("dialog[open]")
    page.send_keys([:shift, "o"], "i")
    expect(dialog_open?).to be(false)
    expect(visits).to eq([])
  end

  it "does not start an O sequence with a modifier held", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")

    page.send_keys([:meta, "o"], "i")
    page.send_keys([:control, "o"], "i")
    page.send_keys([:alt, "o"], "i")

    expect(dialog_open?).to be(false)
    page.send_keys("o", "i")
    expect(page).to have_css(open_issue_dialog)
  end

  it "ends an O sequence on another key and ignores that key", :js do
    projects = seed(infra_issues: 1)
    playwright.clock.install
    visit(project_path(projects[:infra]))
    ready("issue-board", "command-palette")
    record_visits

    page.send_keys("o", "j", "i")

    expect(dialog_open?).to be(false)
    expect(active_tag).to eq("BODY")
    page.send_keys("o", "c")
    page.send_keys("o", "g", "p")
    expect(dialog_open?).to be(false)
    expect(page).to have_current_path(project_path(projects[:infra]))
    expect(visits).to eq([])
    playwright.clock.fast_forward(500)
    page.send_keys("o")
    playwright.clock.fast_forward(700)
    page.send_keys("i")
    expect(page).to have_css(open_issue_dialog)
  end

  it "goes with G I without opening the Open an Issue modal", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.execute_script(<<~JS)
      window.__visits = []
      document.addEventListener("turbo:before-visit", (event) => {
        window.__visits.push(event.detail.url)
        event.preventDefault()
      })
    JS

    page.send_keys("g", "i")

    expect(visits.map { URI(it).path }).to eq([project_path(projects[:infra])])
    expect(dialog_open?).to be(false)
  end

  it "expires a lone O and crosses no prefix with the other", :js do
    projects = seed
    playwright.clock.install
    visit(project_path(projects[:infra]))
    ready("command-palette")
    record_visits

    page.send_keys("o")
    playwright.clock.fast_forward(1200)
    page.send_keys("i")
    page.send_keys("g", "o")
    page.send_keys("o", "g", "i")
    page.send_keys("g", "o", "i")

    expect(dialog_open?).to be(false)
    expect(visits).to eq([])
    page.send_keys("o")
    playwright.clock.fast_forward(800)
    page.send_keys("i")
    expect(page).to have_css(open_issue_dialog)
  end

  it "still goes with G I and G P, and with Shift held", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready

    page.send_keys("g", "p")
    expect(page).to have_current_path(projects_path)
    visit(project_path(projects[:infra]))
    ready
    page.send_keys("g", [:shift, "p"])
    expect(page).to have_current_path(projects_path)
    visit(issue_path(projects[:home].issues.first))
    ready
    page.send_keys("g", [:shift, "i"])
    expect(page).to have_current_path(project_path(projects[:home]))
  end

  it "searches all Projects and moves the active result, then opens it", :js do
    projects = seed(infra_issues: 1)
    create(:issue, user: projects[:home].user, project: projects[:home],
      title: "Fix login again")
    visit(project_path(projects[:infra]))
    ready("command-palette", "issue-board")
    page.send_keys("o", "i")
    expect(page).to have_css(open_issue_dialog)
    record_visits

    page.send_keys("ocjg?")

    expect(open_issue_field.value).to eq("ocjg?")
    expect(visits).to eq([])
    expect(active_tag).to eq("INPUT")
    open_issue_field.fill_in(with: "FIX LOGIN")
    expect(page).to have_css(
      "#{open_issue_dialog} [data-role=palette-result][data-active]",
      text: "HOME-2 Fix login again"
    )
    open_issue_field.send_keys(:up)
    expect(page).to have_css("[data-active]", text: "HOME-2 Fix login again")
    open_issue_field.send_keys(:down)
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    open_issue_field.send_keys(:down)
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    open_issue_field.send_keys(:enter)

    expect(page).to have_css("h1", text: "HOME-1 Fix login")
    expect(page).to have_current_path(
      issue_path(projects[:home].issues.find_by!(title: "Fix login"))
    )
  end

  it "handles Ctrl J and K in Open an Issue", :js do
    projects = seed
    create(:issue, user: projects[:home].user, project: projects[:home],
      title: "Fix login again")
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys("o", "i")
    open_issue_field.fill_in(with: "FIX LOGIN")
    expect(page).to have_css("[data-active]", text: "HOME-2 Fix login again")

    page.send_keys([:control, "j"])

    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    page.send_keys(:home)
    page.send_keys([:control, "k"])
    expect(page).to have_css("[data-active]", text: "HOME-2 Fix login again")
    expect(open_issue_field.value).to eq("FIX LOGIN")
    open_issue_field.send_keys([:control, "k"])
    expect(page).to have_css("[data-active]", text: "HOME-2 Fix login again")
    open_issue_field.send_keys([:control, "j"])
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    open_issue_field.send_keys([:control, "j"])
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    open_issue_field.send_keys([:control, "k"])
    expect(page).to have_css("[data-active]", text: "HOME-2 Fix login again")
    open_issue_field.send_keys([:control, "j"], :enter)
    expect(page).to have_css("h1", text: "HOME-1 Fix login")
    expect(page).to have_current_path(
      issue_path(projects[:home].issues.find_by!(title: "Fix login"))
    )
  end

  it "handles Ctrl N and P in Open an Issue", :js do
    projects = seed
    %w[again more].each do |suffix|
      create(:issue, user: projects[:home].user, project: projects[:home],
        title: "Fix login #{suffix}")
    end
    visit(project_path(projects[:infra]))
    ready("command-palette")
    record_keydowns
    page.send_keys("o", "i")
    open_issue_field.fill_in(with: "fix log")
    expect(page).to have_css("[data-active]", text: "HOME-3 Fix login more")

    press_ignored_combos("n")

    expect(page).to have_css("[data-active]", text: "HOME-3 Fix login more")
    expect_ignored_keydowns("n")
    page.send_keys([:control, "n"])
    expect(page).to have_css("[data-active]", text: "HOME-2 Fix login again")
    expect(keydowns_for("n").last).to eq(["n", "ctrl", true])
    page.send_keys([:control, "n"])
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    page.send_keys([:control, "n"])
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    press_ignored_combos("p")
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    expect_ignored_keydowns("p")
    page.send_keys([:control, "p"])
    expect(page).to have_css("[data-active]", text: "HOME-2 Fix login again")
    expect(keydowns_for("p").last).to eq(["p", "ctrl", true])
    page.send_keys([:control, "p"])
    expect(page).to have_css("[data-active]", text: "HOME-3 Fix login more")
    page.send_keys([:control, "p"])
    expect(page).to have_css("[data-active]", text: "HOME-3 Fix login more")
    expect(open_issue_field.value).to eq("fix log")
    expect(page).to have_css(open_issue_dialog)
    expect(page).to have_current_path(project_path(projects[:infra]))
    expect(page_errors).to eq([])
    page.send_keys([:control, "n"], :enter)
    expect(page).to have_css("h1", text: "HOME-2 Fix login again")
  end

  it "ignores Enter with no results and opens a clicked result", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys("o", "i")
    open_issue_field.fill_in(with: "zzzz")
    expect(page).to have_css("#{open_issue_dialog} p", text: "No Issues match")

    open_issue_field.send_keys(:enter)

    expect(page).to have_css(open_issue_dialog)
    expect(page).to have_current_path(project_path(projects[:infra]))
    open_issue_field.fill_in(with: "login")
    find("#{open_issue_dialog} [data-role=palette-result]").click
    expect(page).to have_css("h1", text: "HOME-1 Fix login")
  end

  it "clears the modal on Escape", :js do
    projects = seed(infra_issues: 8)
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys("o", "i")
    open_issue_field.fill_in(with: "login")
    expect(page).to have_css(recent_rows, count: 1)

    open_issue_field.send_keys(:escape)

    expect(page).to have_no_css("dialog[open]")
    expect(page).to have_field(
      "Search Issues", with: "", exact: true, visible: :all
    )
    page.send_keys("o", "i")
    expect(page).to have_field("Search Issues", with: "", exact: true)
    expect(page).to have_css("#{open_issue_dialog} h4", text: "Recent")
    expect(page).to have_css(recent_rows, count: 8)
  end

  it "shows nothing for a search that answers after the modal closes", :js do
    projects = seed(infra_issues: 8)
    visit(project_path(projects[:infra]))
    ready("command-palette")
    held_searches = Queue.new
    page.driver.with_playwright_page do |playwright|
      playwright.route(/open_issue_search\?query=login$/, ->(route, _request) {
        held_searches << route
      })
      playwright.keyboard.type("oi")
      playwright.keyboard.type("login")
      late_search = held_searches.pop(timeout: 5) ||
        raise("No search request reached the route")
      playwright.keyboard.press("Escape")
      late_search.continue
      late_search.request.response
      playwright.keyboard.type("oi")
    end

    expect(page).to have_field("Search Issues", with: "", exact: true)
    expect(page).to have_css("#{open_issue_dialog} h4", text: "Recent")
    expect(page).to have_css(recent_rows, count: 8)
    page.driver.with_playwright_page do |playwright|
      playwright.unroute(/open_issue_search\?query=login$/)
    end
    visit(projects_path)
  end

  def seed_projects
    user = create(:user)
    %w[GAMMA Beta alpha M0 M1 M2 M3 M4 M5 M6].each_with_index do |key, index|
      create(:issues_project, user:, key:, name: "Proj #{index}")
    end
    login_as(user)
    user
  end

  def open_project_field
    find_field("Search Projects", exact: true)
  end

  def open_project_dialog
    "dialog[open][aria-label='Open a Project']"
  end

  def project_rows
    "#{open_project_dialog} [data-role=palette-result]"
  end

  def project_row_texts
    all(project_rows).map { it.text.squish }
  end

  it "opens Open a Project with O P and lists every Project", :js do
    user = seed_projects
    visit(project_path(user.issues_projects.find_by!(key: "M0")))
    ready("command-palette")

    page.send_keys("o", "p")

    expect(page).to have_css(open_project_dialog)
    expect(page.evaluate_script("document.activeElement.ariaLabel")).to eq(
      "Search Projects"
    )
    expect(page).to have_css(project_rows, count: 10)
    expect(project_row_texts.first(4)).to eq(
      ["alpha Proj 2", "Beta Proj 1", "GAMMA Proj 0", "M0 Proj 3"]
    )
    expect(page).to have_css("#{project_rows}[data-active]", text: "alpha")
    expect(page).to have_no_content("No projects yet")
    open_project_field.send_keys(:enter)
    expect(page).to have_current_path(
      project_path(user.issues_projects.find_by!(key: "alpha"))
    )
  end

  it "opens Open a Project with O then P and closes it with Escape", :js do
    seed_projects
    visit(labels_path)
    ready("command-palette")

    page.send_keys("o", "p")

    expect(page).to have_css(project_rows, count: 10)
    page.send_keys(:escape)
    expect(page).to have_no_css("dialog[open]")
  end

  it "opens with O then Shift P but not Shift O then P", :js do
    seed_projects
    visit(projects_path)
    ready("command-palette")

    page.send_keys("o", [:shift, "p"])

    expect(page).to have_css(open_project_dialog)
    page.send_keys(:escape)
    expect(page).to have_no_css("dialog[open]")
    page.send_keys([:shift, "o"], "p")
    expect(dialog_open?).to be(false)
  end

  it "ignores O P with a modifier, after a delay or on another key", :js do
    seed_projects
    playwright.clock.install
    visit(projects_path)
    ready("command-palette")

    page.send_keys([:meta, "o"], "p")
    page.send_keys([:control, "o"], "p")
    page.send_keys([:alt, "o"], "p")
    page.send_keys("o", [:meta, "p"])
    page.send_keys("o", [:control, "p"])
    page.send_keys("o", [:alt, "p"])
    page.send_keys("o", "x", "p")
    page.send_keys("o")
    playwright.clock.fast_forward(1200)
    page.send_keys("p")

    expect(dialog_open?).to be(false)
    page.send_keys("o", "p")
    expect(page).to have_css(open_project_dialog)
  end

  it "ignores O P in a text field or under another dialog", :js do
    user = seed_projects
    project = user.issues_projects.find_by!(key: "M0")
    visit(new_project_issue_path(project))
    ready("command-palette")

    page.send_keys("o", "p")

    expect(find_field("Title").value).to eq("op")
    expect(page).to have_no_css("dialog[open]")
    blur_focus
    page.send_keys("?")
    page.send_keys("o", "p")
    expect(page).to have_no_css(open_project_dialog)
    page.send_keys(:escape)
    page.send_keys([:meta, "k"])
    palette_field.send_keys("o", "p")
    expect(palette_field.value).to eq("op")
    expect(page).to have_no_css(open_project_dialog)
    page.send_keys(:escape)
    page.send_keys(:escape)
    page.send_keys("o", "i")
    expect(page).to have_css(open_issue_dialog)
    page.send_keys("o", "p")
    expect(page).to have_no_css(open_project_dialog)
  end

  it "filters, moves the highlight and opens a Project Board", :js do
    user = seed_projects
    visit(projects_path)
    ready("command-palette")
    page.send_keys("o", "p")
    expect(page).to have_css(project_rows, count: 10)

    open_project_field.fill_in(with: "  PROJ 1  ")
    expect(page).to have_css(project_rows, count: 1)
    expect(project_row_texts).to eq(["Beta Proj 1"])
    open_project_field.fill_in(with: "m")
    expect(page).to have_css(project_rows, count: 8)
    expect(page).to have_css("#{project_rows}[data-active]", text: "GAMMA")
    open_project_field.send_keys(:down)
    expect(page).to have_css("[data-active]", text: "M0")
    open_project_field.send_keys([:control, "j"])
    expect(page).to have_css("[data-active]", text: "M1")
    open_project_field.send_keys([:control, "k"])
    expect(page).to have_css("[data-active]", text: "M0")
    open_project_field.send_keys(:up)
    expect(page).to have_css("[data-active]", text: "GAMMA")
    open_project_field.fill_in(with: "")
    expect(page).to have_css(project_rows, count: 10)
    expect(page).to have_css("#{project_rows}[data-active]", text: "alpha")
    open_project_field.fill_in(with: "m")
    expect(page).to have_css(project_rows, count: 8)
    expect(page).to have_css("#{project_rows}[data-active]", text: "GAMMA")
    open_project_field.send_keys(:down, :enter)

    expect(page).to have_current_path(
      project_path(user.issues_projects.find_by!(key: "M0"))
    )
  end

  it "handles Ctrl N and P in Open a Project", :js do
    seed_projects
    visit(projects_path)
    ready("command-palette")
    record_keydowns
    page.send_keys("o", "p")
    open_project_field.fill_in(with: "m")
    expect(page).to have_css(project_rows, count: 8)
    expect(page).to have_css("#{project_rows}[data-active]", text: "GAMMA")

    page.send_keys([:control, "n"])

    expect(page).to have_css("[data-active]", text: "M0")
    expect(keydowns_for("n").last).to eq(["n", "ctrl", true])
    page.send_keys([:control, "p"])
    expect(page).to have_css("[data-active]", text: "GAMMA")
    expect(keydowns_for("p").last).to eq(["p", "ctrl", true])
    page.send_keys(*Array.new(20) { [:control, "n"] })
    expect(page).to have_css("[data-active]", text: "M6")
    page.send_keys([:control, "n"])
    expect(page).to have_css("[data-active]", text: "M6")
    page.send_keys([:control, "p"])
    expect(page).to have_css("[data-active]", text: "M5")
    expect(page).to have_current_path(projects_path)
  end

  it "opens a clicked Project and clears the field on Escape", :js do
    user = seed_projects
    visit(projects_path)
    ready("command-palette")
    page.send_keys("o", "p")
    open_project_field.fill_in(with: "beta")
    expect(page).to have_css(project_rows, count: 1)

    open_project_field.send_keys(:escape)

    expect(page).to have_no_css("dialog[open]")
    expect(page).to have_field(
      "Search Projects", with: "", exact: true, visible: :all
    )
    expect(page).to have_current_path(projects_path)
    page.send_keys("o", "p")
    expect(page).to have_field("Search Projects", with: "", exact: true)
    expect(page).to have_css(project_rows, count: 10)
    open_project_field.fill_in(with: "beta")
    find(project_rows).click
    expect(page).to have_current_path(
      project_path(user.issues_projects.find_by!(key: "Beta"))
    )
  end

  it "shows the empty messages and ignores Enter with no row", :js do
    seed_projects
    visit(projects_path)
    ready("command-palette")
    page.send_keys("o", "p")
    open_project_field.fill_in(with: "zzzz")
    expect(page).to have_css(open_project_dialog, text: "No matching projects")

    open_project_field.send_keys(:enter)

    expect(page).to have_css(open_project_dialog)
    expect(page).to have_current_path(projects_path)
    page.send_keys(:escape)
    login_as(create(:user))
    visit(projects_path)
    ready("command-palette")
    page.send_keys("o", "p")
    expect(page).to have_css(open_project_dialog, text: "No projects yet")
    expect(page).to have_no_css("#{open_project_dialog} [data-active]")
    open_project_field.send_keys(:enter)
    expect(page).to have_current_path(projects_path)
    within(open_project_dialog) { click_link("New Project") }
    expect(page).to have_current_path(new_project_path)
  end

  it "shows the results for the latest text after a slow reply", :js do
    seed_projects
    visit(projects_path)
    ready("command-palette")
    page.send_keys("o", "p")
    expect(page).to have_css(project_rows, count: 10)
    page.execute_script(<<~JS)
      window.__renders = null
      document.addEventListener("turbo:before-frame-render", (event) => {
        if (!event.target.getAttribute("src").endsWith("query=m")) return
        window.__renders = []
        const input = document.querySelector(
          "dialog[aria-label='Open a Project'] " +
            "[data-command-palette-target=query]"
        )
        input.value = "m0"
        input.dispatchEvent(new Event("input", {bubbles: true}))
      }, {capture: true})
      document.addEventListener("turbo:frame-render", (event) => {
        window.__renders?.push(event.target
          .querySelectorAll("[data-role=palette-result]").length)
      })
    JS

    open_project_field.send_keys("m")

    expect(page).to have_css(project_rows, count: 1)
    expect(project_row_texts).to eq(["M0 Proj 3"])
    renders = page.evaluate_script("window.__renders")
    expect(renders).not_to be_empty
    expect(renders).to all(be <= 1)
  end

  it "lists the Open actions in the palette and filters them", :js do
    user = seed_projects
    visit(project_path(user.issues_projects.find_by!(key: "M0")))
    ready("command-palette")
    page.send_keys([:meta, "k"])

    labels = all("[data-palette-action]").map { it.text.squish }
    expect(labels).to eq(
      [
        "Create Issue C", "Go to Issues G I", "Go to Projects G P",
        "Open an Issue O I", "Open a Project O P", "Create Project"
      ]
    )
    palette_field.fill_in(with: "open")
    expect(all("[data-palette-action]").map { it.text.squish }).to eq(
      ["Open an Issue O I", "Open a Project O P"]
    )
    palette_field.fill_in(with: "project")
    expect(all("[data-palette-action]").map { it.text.squish }).to include(
      "Open a Project O P"
    )
    expect(page).to have_no_css("[data-palette-action]", text: "Open an Issue")
  end

  it "opens Open a Project from the palette by click and by Enter", :js do
    user = seed_projects
    visit(project_path(user.issues_projects.find_by!(key: "M0")))
    ready("command-palette")
    page.send_keys([:meta, "k"])

    find("[data-palette-action='Open a Project']").click

    expect(page).to have_css(open_project_dialog)
    expect(page).to have_no_css("dialog[open][aria-label='Command palette']")
    expect(page.evaluate_script("document.activeElement.ariaLabel")).to eq(
      "Search Projects"
    )
    expect(page).to have_css(project_rows, count: 10)
    page.send_keys(:escape)
    page.send_keys([:meta, "k"])
    palette_field.fill_in(with: "open a pro")
    expect(page).to have_css(
      "[data-palette-action][data-active]", text: "Open a Project"
    )
    palette_field.send_keys(:enter)
    expect(page).to have_css(open_project_dialog)
    expect(page).to have_no_css("dialog[open][aria-label='Command palette']")
    expect(page).to have_css(project_rows, count: 10)
  end

  it "opens Open an Issue from the palette by click and by Enter", :js do
    projects = seed(infra_issues: 8)
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys([:meta, "k"])

    find("[data-palette-action='Open an Issue']").click

    expect(page).to have_css(open_issue_dialog)
    expect(page).to have_no_css("dialog[open][aria-label='Command palette']")
    expect(page).to have_css("#{open_issue_dialog} h4", text: "Recent")
    page.send_keys(:escape)
    page.send_keys([:meta, "k"])
    palette_field.fill_in(with: "open an")
    palette_field.send_keys(:enter)
    expect(page).to have_css(open_issue_dialog)
    expect(page).to have_no_css("dialog[open][aria-label='Command palette']")
    expect(page).to have_css(recent_rows, count: 8)
    page.send_keys(:escape)
    expect(page).to have_no_css("dialog[open]")
    open_palette
    expect(page).to have_css("[data-palette-action]", text: "Create Project")
  end
end

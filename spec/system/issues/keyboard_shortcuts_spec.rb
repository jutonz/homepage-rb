require "rails_helper"

RSpec.describe "Issues keyboard shortcuts", type: :system do
  def seed
    user = create(:user)
    infra = create(:issues_project, user:, name: "Infra", key: "INFRA")
    home = create(:issues_project, user:, name: "Homepage", key: "HOME")
    create_list(:issue, 12, user:, project: infra)
    create(:issue, user:, project: home, title: "Fix login")
    login_as(user)
    {infra:, home:}
  end

  def ready(*controllers)
    wait_for_stimulus("keyboard-shortcuts")
    controllers.each { wait_for_stimulus(it) }
  end

  def palette_field
    find_field("Search Issues and Projects")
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

  def record_keydowns
    page.execute_script(<<~JS)
      window.__keydowns = []
      window.__errors = []
      window.addEventListener("keydown", (event) => {
        const modifiers = ["ctrl", "meta", "alt", "shift"]
          .filter((name) => event[`${name}Key`]).join("+")
        window.__keydowns.push([event.key, modifiers, event.defaultPrevented])
      })
      const consoleError = console.error
      console.error = (...args) => {
        window.__errors.push(args.map(String).join(" "))
        consoleError(...args)
      }
    JS
  end

  def keydowns_for(*keys)
    page.evaluate_script("window.__keydowns").select { keys.include?(it[0]) }
  end

  def page_errors
    page.evaluate_script("window.__errors")
  end

  def press_ignored_combos(key)
    page.send_keys([:meta, key], [:alt, key])
    page.send_keys([:control, :meta, key], [:control, :alt, key])
    page.execute_script(<<~JS)
      document.activeElement.dispatchEvent(new KeyboardEvent("keydown",
        {key: "#{key}", ctrlKey: true, shiftKey: true, bubbles: true}))
      document.activeElement.dispatchEvent(new KeyboardEvent("keydown",
        {key: "#{key.upcase}", ctrlKey: true, bubbles: true}))
    JS
  end

  def expect_ignored_keydowns(key)
    expect(keydowns_for(key)).to eq(
      [
        [key, "meta", false], [key, "alt", false],
        [key, "ctrl+meta", false], [key, "ctrl+alt", false],
        [key, "ctrl+shift", false]
      ]
    )
    expect(keydowns_for(key.upcase)).to eq([[key.upcase, "ctrl", false]])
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
    expect(page).to have_css("[data-palette-action]", count: 4)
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

    expect(page).to have_css("[data-palette-action]", count: 4)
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

  it "moves the highlight with Ctrl J and K in the palette", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys([:meta, "k"])
    palette_field.fill_in(with: "home")
    expect(page).to have_css("[data-active]", text: "HOME Homepage")

    palette_field.send_keys([:control, "k"])

    expect(page).to have_css("[data-active]", text: "HOME Homepage")
    expect(page).to have_css("dialog[open]")
    palette_field.send_keys([:control, "j"])
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    palette_field.send_keys([:control, "j"])
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    palette_field.send_keys([:control, "k"])
    expect(page).to have_css("[data-active]", text: "HOME Homepage")
    palette_field.send_keys([:control, "j"], :enter)
    expect(page).to have_css("h1", text: "HOME-1 Fix login")
    expect(page).to have_no_css("dialog[open]")
  end

  it "ignores all but plain Ctrl J and K in the palette", :js do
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
    page.send_keys(:end)
    page.send_keys([:shift, "j"])
    expect(palette_field.value).to eq("homeJ")
    expect(keydowns_for("J").last).to eq(["J", "shift", false])
  end

  it "does nothing for Ctrl J and K with no results in the palette", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys([:meta, "k"])
    record_keydowns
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
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette", "issue-board")
    page.send_keys([:meta, "k"])
    palette_field.fill_in(with: "infra")
    expect(page).to have_css("turbo-frame [data-role=palette-result]")

    palette_field.send_keys(:escape)

    expect(page).to have_no_css("dialog[open]")
    page.send_keys([:meta, "k"])
    expect(page).to have_field("Search Issues and Projects", with: "")
    expect(page).to have_css("[data-palette-action]", count: 4)
    expect(page).to have_no_css("turbo-frame [data-role=palette-result]")
    palette_field.fill_in(with: "go to issues")
    palette_field.send_keys(:enter)
    expect(page).to have_no_css("dialog[open]")
    page.send_keys("j")
    expect(focused_text).to include("INFRA-12")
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
    visit(issue_path(projects[:home].issues.first))
    ready

    page.send_keys("g")
    page.send_keys("i")

    expect(page).to have_current_path(home_path)
    ready
    record_visits
    page.send_keys("g")
    sleep(1.2)
    page.send_keys("p")
    expect(visits).to eq([])
  end

  it "accepts P 0.8 seconds after G", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready

    page.send_keys("g")
    sleep(0.8)
    page.send_keys("p")

    expect(page).to have_current_path(projects_path)
  end

  it "ends a G sequence on J without moving the Board focus", :js do
    projects = seed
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
    projects = seed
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
    projects = seed
    visit(project_path(projects[:infra]))
    ready("issue-board")

    page.send_keys("k")
    expect(focused_text).to include("INFRA-12")
    page.send_keys("j", "j")
    expect(focused_text).to include("INFRA-10")
    page.send_keys("k")
    expect(focused_text).to include("INFRA-11")
    page.send_keys(*(["j"] * 15))
    expect(focused_text).to match(/INFRA-1\s+Issue/)
    page.send_keys(*(["k"] * 15))
    expect(focused_text).to include("INFRA-12")
    page.send_keys(:enter)
    expect(page).to have_css("h1", text: "INFRA-12")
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

  it "shows the shortcuts overlay and blocks keys behind it", :js do
    projects = seed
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
    expect(focused_text).to include("INFRA-12")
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
    projects = seed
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
    sleep(0.5)

    expect(page.evaluate_script("window.__fetches")).to eq([])
    page.send_keys([:meta, "k"])
    expect(page).to have_no_css("turbo-frame [data-role=palette-result]")
    palette_field.fill_in(with: "infra")
    expect(page).to have_css("turbo-frame [data-role=palette-result]")
    expect(page.evaluate_script("window.__fetches").size).to eq(1)
  end

  it "shows nothing for a search that answers after the palette closes", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.driver.with_playwright_page do |playwright|
      playwright.route("**/palette_search**", ->(route, _request) {
        sleep(1.0)
        route.continue
      })
      playwright.keyboard.press("Meta+KeyK")
      playwright.keyboard.type("infra")
      sleep(0.3)
      playwright.keyboard.press("Escape")
      sleep(2)
      playwright.keyboard.press("Meta+KeyK")
    end

    expect(page).to have_field("Search Issues and Projects", with: "")
    expect(page).to have_css("[data-palette-action]", count: 4)
    rows = page.evaluate_script(
      "document.querySelectorAll('turbo-frame [data-role=palette-result]')" \
      ".length"
    )
    expect(rows).to eq(0)
    page.driver.with_playwright_page do |playwright|
      playwright.unroute("**/palette_search**")
    end
    visit(projects_path)
  end

  it "drops a palette reply for an earlier query during a later key", :js do
    projects = seed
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
    page.driver.with_playwright_page do |playwright|
      playwright.route(/palette_search\?query=inf$/, ->(route, _request) {
        Thread.new do
          sleep(0.3)
          route.continue
        end
      })
      playwright.keyboard.type("inf")
      sleep(0.15)
      playwright.evaluate(<<~JS)
        () => {
          const input = document.querySelector(
            "[data-command-palette-target=query]"
          )
          let ticks = 0
          const timer = setInterval(() => {
            input.value = "infr"
            input.dispatchEvent(new Event("input", {bubbles: true}))
            if (++ticks >= 30) clearInterval(timer)
          }, 20)
        }
      JS
      sleep(1.2)
    end

    expect(page).to have_css("turbo-frame [data-role=palette-result]")
    expect(page.evaluate_script("window.__renders")).to eq(["infr"])
    page.driver.with_playwright_page do |playwright|
      playwright.unroute(/palette_search\?query=inf$/)
    end
  end

  it "opens the Open an Issue modal with O I on a Board", :js do
    projects = seed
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
    projects = seed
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
    expect(page).to have_css("[data-active]", text: "INFRA-12")
    open_issue_field.send_keys([:control, "j"])
    expect(page).to have_css("[data-active]", text: "INFRA-11")
    open_issue_field.send_keys(:down, :down, :down, :down, :down)
    expect(page).to have_css("[data-active]", text: "INFRA-6")
    open_issue_field.send_keys(:down, [:control, "j"])
    expect(page).to have_css("[data-active]", text: "INFRA-6")
    open_issue_field.send_keys(:up, :up, :up, :up, :up, :up, :up, :up)
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    open_issue_field.send_keys(:enter)
    expect(page).to have_css("h1", text: "HOME-1 Fix login")
  end

  it "opens a clicked Recent Issue", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys("o", "i")
    expect(page).to have_css(recent_rows, count: 8)

    find(recent_rows, text: "INFRA-12").click

    expect(page).to have_current_path(
      issue_path(projects[:infra].issues.find_by!(number: 12))
    )
  end

  it "shows a changed Issue first and drops a closed one on reopen", :js do
    projects = seed
    infra = projects[:infra]
    visit(project_path(infra))
    ready("command-palette")
    page.send_keys("o", "i")
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    open_issue_field.send_keys(:escape)
    expect(page).to have_no_css("dialog[open]")
    expect(page).to have_no_css("#open_issue_results a", visible: :all)

    infra.issues.find_by!(number: 3).update!(title: "Edited title")
    projects[:home].issues.first.update!(status: :done)
    page.send_keys("o", "i")

    expect(page).to have_css("[data-active]", text: "INFRA-3 Edited title")
    expect(page).to have_no_css(recent_rows, text: "HOME-1")
    expect(page).to have_css(recent_rows, count: 8)
  end

  it "swaps the Recent list for search and back as the user types", :js do
    projects = seed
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
    expect(page).to have_css("[data-active]", text: "INFRA-12")
    open_issue_field.send_keys(:down, :down)
    expect(page).to have_css("[data-active]", text: "INFRA-10")
    open_issue_field.fill_in(with: "")

    expect(page).to have_css("#{open_issue_dialog} h4", text: "Recent")
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    expect(page).to have_css(recent_rows, count: 8)
  end

  it "shows the Recent list after a key typed and deleted at once", :js do
    projects = seed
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

  it "shows nothing when the user has no open Issues", :js do
    user = create(:user)
    project = create(:issues_project, user:)
    create(:issue, user:, project:, status: :done)
    create(:issue, user:, project:, status: :cancelled)
    login_as(user)
    visit(project_path(project))
    ready("command-palette")
    page.execute_script(<<~JS)
      window.__loads = 0
      document.addEventListener("turbo:frame-load", () => window.__loads++)
    JS

    page.send_keys("o", "i")

    expect(page).to have_css(open_issue_dialog)
    sleep(0.5)
    expect(page.evaluate_script("window.__loads")).to eq(1)
    expect(page).to have_no_css("#{open_issue_dialog} h4")
    expect(page).to have_no_css(recent_rows)
    expect(page).to have_no_content("No Issues match")
  end

  it "drops a Recent reply that lands after the modal closes", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.execute_script(<<~JS)
      window.__fetches = 0
      document.addEventListener("turbo:before-fetch-request", () => {
        window.__fetches++
      })
    JS
    page.driver.with_playwright_page do |playwright|
      playwright.route("**/open_issue_search**", ->(route, _request) {
        Thread.new do
          sleep(0.8)
          route.continue
        end
      })
      playwright.keyboard.type("oi")
      sleep(0.2)
      playwright.keyboard.press("Escape")
      sleep(1.2)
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
    visit(project_path(projects[:infra]))
    ready("command-palette")
    record_open_issue_renders
    page.driver.with_playwright_page do |playwright|
      playwright.route(/open_issue_search\?query=$/, ->(route, _request) {
        Thread.new do
          sleep(0.3)
          route.continue
        end
      })
      playwright.keyboard.type("oi")
      playwright.evaluate(<<~JS)
        () => {
          const input = document.querySelector(
            "dialog[aria-label='Open an Issue'] input"
          )
          let ticks = 0
          const timer = setInterval(() => {
            input.value = "login"
            input.dispatchEvent(new Event("input", {bubbles: true}))
            if (++ticks >= 30) clearInterval(timer)
          }, 20)
        }
      JS
      sleep(1.2)
    end

    expect(page).to have_css(recent_rows, count: 1, text: "HOME-1 Fix login")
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
    page.driver.with_playwright_page do |playwright|
      playwright.route(/open_issue_search\?query=$/, ->(route, _request) {
        Thread.new do
          sleep(1.0)
          route.continue
        end
      })
      playwright.keyboard.type("oi")
      playwright.keyboard.type("login")
      sleep(1.5)
    end

    expect(page).to have_css(recent_rows, count: 1, text: "HOME-1 Fix login")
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
    projects = seed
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
    projects = seed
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
    projects = seed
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
    projects = seed
    visit(project_path(projects[:infra]))
    ready("issue-board", "command-palette")
    record_visits

    page.send_keys("o", "j", "i")

    expect(dialog_open?).to be(false)
    expect(active_tag).to eq("BODY")
    page.send_keys("o", "c")
    page.send_keys("o", "p")
    expect(page).to have_current_path(project_path(projects[:infra]))
    expect(visits).to eq([])
    sleep(0.5)
    page.send_keys("o")
    sleep(0.7)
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
    visit(project_path(projects[:infra]))
    ready("command-palette")
    record_visits

    page.send_keys("o")
    sleep(1.2)
    page.send_keys("i")
    page.send_keys("g", "o")
    page.send_keys("o", "g", "i")
    page.send_keys("g", "o", "i")

    expect(dialog_open?).to be(false)
    expect(visits).to eq([])
    page.send_keys("o")
    sleep(0.8)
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
    projects = seed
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

  it "moves the highlight with Ctrl J and K in Open an Issue", :js do
    projects = seed
    create(:issue, user: projects[:home].user, project: projects[:home],
      title: "Fix login again")
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.send_keys("o", "i")
    open_issue_field.fill_in(with: "FIX LOGIN")
    expect(page).to have_css("[data-active]", text: "HOME-2 Fix login again")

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

  it "ignores all but plain Ctrl J and K in Open an Issue", :js do
    projects = seed
    create(:issue, user: projects[:home].user, project: projects[:home],
      title: "Fix login again")
    visit(project_path(projects[:infra]))
    ready("command-palette")
    record_keydowns
    page.send_keys("o", "i")
    open_issue_field.fill_in(with: "FIX LOGIN")
    expect(page).to have_css("[data-active]", text: "HOME-2 Fix login again")

    press_ignored_combos("j")

    expect(page).to have_css("[data-active]", text: "HOME-2 Fix login again")
    expect_ignored_keydowns("j")
    page.send_keys([:control, "j"])
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    press_ignored_combos("k")
    expect(page).to have_css("[data-active]", text: "HOME-1 Fix login")
    expect_ignored_keydowns("k")
    page.send_keys(:home)
    page.send_keys([:control, "k"])
    expect(page).to have_css("[data-active]", text: "HOME-2 Fix login again")
    expect(open_issue_field.value).to eq("FIX LOGIN")
    page.send_keys(:end)
    page.send_keys([:shift, "j"])
    expect(open_issue_field.value).to eq("FIX LOGINJ")
    expect(keydowns_for("J").last).to eq(["J", "shift", false])
  end

  it "does nothing for Ctrl J and K with no results in Open an Issue", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    record_keydowns
    page.send_keys("o", "i")
    open_issue_field.fill_in(with: "zzzz")
    expect(page).to have_css("#{open_issue_dialog} p", text: "No Issues match")

    page.send_keys([:control, "j"], [:control, "k"])

    expect(keydowns_for("j", "k").last(2)).to eq(
      [["j", "ctrl", true], ["k", "ctrl", true]]
    )
    expect(page).to have_css(open_issue_dialog)
    expect(open_issue_field.value).to eq("zzzz")
    expect(page).to have_current_path(project_path(projects[:infra]))
    expect(page_errors).to eq([])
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
    projects = seed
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
    projects = seed
    visit(project_path(projects[:infra]))
    ready("command-palette")
    page.driver.with_playwright_page do |playwright|
      playwright.route("**/open_issue_search**", ->(route, _request) {
        sleep(1.0)
        route.continue
      })
      playwright.keyboard.type("oi")
      playwright.keyboard.type("login")
      sleep(0.3)
      playwright.keyboard.press("Escape")
      sleep(2)
      playwright.keyboard.type("oi")
    end

    expect(page).to have_field("Search Issues", with: "", exact: true)
    expect(page).to have_css("#{open_issue_dialog} h4", text: "Recent")
    expect(page).to have_css(recent_rows, count: 8)
    page.driver.with_playwright_page do |playwright|
      playwright.unroute("**/open_issue_search**")
    end
    visit(projects_path)
  end
end

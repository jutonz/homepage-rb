require "rails_helper"

RSpec.describe "Issue dialogs after history moves", type: :system do
  def seed
    user = create(:user)
    infra = create(:issues_project, user:, name: "Infra", key: "INFRA")
    home = create(:issues_project, user:, name: "Homepage", key: "HOME")
    create_list(:issue, 3, user:, project: infra)
    create(:issue, user:, project: home, title: "Fix login")
    login_as(user)
    {infra:, home:}
  end

  def ready
    wait_for_stimulus("keyboard-shortcuts")
    wait_for_stimulus("command-palette")
  end

  def open_dialog_count
    page.evaluate_script("document.querySelectorAll('dialog[open]').length")
  end

  def focus_in_dialog?
    page.evaluate_script("!!document.activeElement.closest('dialog')")
  end

  def dialog_field_values
    page.evaluate_script(
      "[...document.querySelectorAll('dialog input')].map(i => i.value)"
    )
  end

  def dialog_frames_with_src
    page.evaluate_script(
      "document.querySelectorAll('dialog turbo-frame[src]').length"
    )
  end

  def dialog_result_rows
    page.evaluate_script(
      "document.querySelectorAll(" \
        "'dialog turbo-frame [data-role=palette-result]').length"
    )
  end

  def record_search_requests
    page.execute_script(<<~JS)
      window.__searches = []
      document.addEventListener("turbo:before-fetch-request", (event) => {
        window.__searches.push(event.detail.url.toString())
      })
    JS
  end

  def search_requests
    page.evaluate_script("window.__searches")
  end

  def wait_for_morph
    page.document.synchronize do
      raise Capybara::ElementNotFound, "no morph yet" unless
        page.evaluate_script("window.__morphed")
    end
  end

  def expect_every_dialog_closed_and_empty
    expect(open_dialog_count).to eq(0)
    expect(focus_in_dialog?).to be(false)
    expect(dialog_field_values.uniq).to eq([""])
    expect(dialog_frames_with_src).to eq(0)
    expect(dialog_result_rows).to eq(0)
  end

  it "restores the Board with no dialog after a keyboard pick", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready
    page.send_keys("o", "i")
    field = find_field("Search Issues", exact: true)
    expect(page).to have_css("dialog[open] [data-role=palette-result]")
    field.fill_in(with: "login")
    expect(page).to have_css(
      "dialog[open] [data-active]", text: "HOME-1 Fix login"
    )
    field.send_keys(:enter)
    expect(page).to have_css("h1", text: "HOME-1 Fix login")

    page.go_back

    expect(page).to have_no_css("h1", text: "HOME-1 Fix login")
    expect(page).to have_current_path(project_path(projects[:infra]))
    expect_every_dialog_closed_and_empty
    page.scroll_to(:bottom)
    expect(page).to have_no_css("dialog[open]", visible: :all)
    record_search_requests
    page.send_keys("j")
    expect(focused_row_text("issue")).to include("INFRA-3")
    page.send_keys("x")
    expect(dialog_field_values.uniq).to eq([""])
    expect(search_requests).to eq([])
    page.send_keys("o", "i")
    expect(page).to have_css(
      "dialog[open][aria-label='Open an Issue']:modal"
    )
    expect(page).to have_field("Search Issues", exact: true, with: "")
    expect(page).to have_css("dialog[open] [data-role=palette-result]")
    page.send_keys(:escape)
    expect(page).to have_no_css("dialog[open]")
    expect(page).to have_no_css(
      "#open_issue_results [data-role=palette-result]", visible: :all
    )
  end

  it "restores the Board with no dialog after a Recent pick", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready
    page.send_keys("o", "i")
    expect(page).to have_css("dialog[open] [data-active]")
    find_field("Search Issues", exact: true).send_keys(:enter)
    expect(page).to have_no_current_path(project_path(projects[:infra]))
    expect(page).to have_css("h1")

    page.go_back

    expect(page).to have_current_path(project_path(projects[:infra]))
    expect(page).to have_css("[data-role=issue]", text: "INFRA-3")
    expect_every_dialog_closed_and_empty
  end

  it "restores the Board with no dialog after a click", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready
    page.send_keys("o", "i")
    find("dialog[open] [data-role=palette-result]", text: "HOME-1").click
    expect(page).to have_css("h1", text: "HOME-1 Fix login")

    page.go_back

    expect(page).to have_no_css("h1", text: "HOME-1 Fix login")
    expect_every_dialog_closed_and_empty
    page.send_keys("j")
    expect(focused_row_text("issue")).to include("INFRA-3")
  end

  it "keeps the dialog open until the picked page renders", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready
    page.execute_script(<<~JS)
      window.__openAtBeforeCache = null
      document.addEventListener("turbo:before-cache", () => {
        window.__openAtBeforeCache ??=
          document.querySelectorAll("dialog[open]").length
      }, { capture: true })
    JS
    page.send_keys("o", "i")
    find("dialog[open] [data-role=palette-result]", text: "HOME-1").click

    expect(page).to have_css("h1", text: "HOME-1 Fix login")
    expect(page.evaluate_script("window.__openAtBeforeCache")).to eq(1)
  end

  it "keeps the dialog open until a page picked with Enter renders", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready
    page.execute_script(<<~JS)
      window.__openAtBeforeCache = null
      document.addEventListener("turbo:before-cache", () => {
        window.__openAtBeforeCache ??=
          document.querySelectorAll("dialog[open]").length
      }, { capture: true })
    JS
    page.send_keys("o", "i")
    field = find_field("Search Issues", exact: true)
    field.fill_in(with: "login")
    expect(page).to have_css(
      "dialog[open] [data-active]", text: "HOME-1 Fix login"
    )
    field.send_keys(:enter)

    expect(page).to have_css("h1", text: "HOME-1 Fix login")
    expect(page.evaluate_script("window.__openAtBeforeCache")).to eq(1)
  end

  it "closes the palette after a Project search pick", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready
    page.send_keys([:meta, "k"])
    field = find_field("Search Issues and Projects")
    field.fill_in(with: "homepage")
    expect(page).to have_css(
      "turbo-frame [data-role=palette-result]", text: "HOME Homepage"
    )
    field.send_keys(:down, :enter)
    expect(page).to have_css("h1", text: "Homepage")

    page.go_back

    expect(page).to have_no_css("h1", text: "Homepage")
    expect_every_dialog_closed_and_empty
    page.send_keys([:meta, "k"])
    expect(page).to have_field("Search Issues and Projects", with: "")
    expect(page).to have_no_css("turbo-frame [data-role=palette-result]")
  end

  it "closes the palette after an Issue search pick", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready
    page.send_keys([:meta, "k"])
    field = find_field("Search Issues and Projects")
    field.fill_in(with: "login")
    expect(page).to have_css(
      "turbo-frame [data-role=palette-result]", text: "HOME-1 Fix login"
    )
    field.send_keys(:down, :enter)
    expect(page).to have_css("h1", text: "HOME-1 Fix login")

    page.go_back

    expect(page).to have_no_css("h1", text: "HOME-1 Fix login")
    expect_every_dialog_closed_and_empty
    page.send_keys([:meta, "k"])
    expect(page).to have_field("Search Issues and Projects", with: "")
    expect(page).to have_no_css("turbo-frame [data-role=palette-result]")
  end

  it "closes the Open a Project dialog after a pick", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready
    page.send_keys("o", "p")
    field = find_field("Search Projects", exact: true)
    field.fill_in(with: "homepage")
    expect(page).to have_css(
      "dialog[open] [data-role=palette-result]", text: "HOME Homepage"
    )
    field.send_keys(:down, :enter)
    expect(page).to have_css("h1", text: "Homepage")

    page.go_back

    expect(page).to have_no_css("h1", text: "Homepage")
    expect_every_dialog_closed_and_empty
    page.send_keys("o", "p")
    expect(page).to have_field("Search Projects", with: "")
  end

  it "closes the palette after a navigation action", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready
    page.send_keys([:meta, "k"])
    field = find_field("Search Issues and Projects")
    field.fill_in(with: "go to proj")
    expect(page).to have_css(
      "[data-palette-action]", text: "Go to Projects"
    )
    field.send_keys(:enter)
    expect(page).to have_current_path(projects_path)
    expect(page).to have_no_css("[data-role=issue]")

    page.go_back

    expect(page).to have_current_path(project_path(projects[:infra]))
    expect(page).to have_css("[data-role=issue]", text: "INFRA-3")
    expect_every_dialog_closed_and_empty
  end

  it "closes the help dialog after Back then Forward", :js do
    projects = seed
    visit(project_path(projects[:home]))
    ready
    page.send_keys("j", :enter)
    expect(page).to have_css("h1", text: "HOME-1 Fix login")
    ready
    page.send_keys("?")
    expect(page).to have_css("dialog[open][aria-label='Keyboard shortcuts']")

    page.go_back
    expect(page).to have_no_css("h1", text: "HOME-1 Fix login")
    page.go_forward

    expect(page).to have_css("h1", text: "HOME-1 Fix login")
    expect(open_dialog_count).to eq(0)
    page.send_keys("?")
    expect(page).to have_css(
      "dialog[open][aria-label='Keyboard shortcuts']:modal"
    )
  end

  it "closes the Open an Issue dialog after Back then Forward", :js do
    projects = seed
    visit(projects_path)
    wait_for_stimulus("keyboard-shortcuts")
    click_on("Infra")
    expect(page).to have_current_path(project_path(projects[:infra]))
    ready
    page.send_keys("o", "i")
    expect(page).to have_css("dialog[open] [data-role=palette-result]")
    find_field("Search Issues", exact: true).fill_in(with: "login")
    expect(page).to have_css(
      "dialog[open] [data-active]", text: "HOME-1 Fix login"
    )

    page.go_back
    expect(page).to have_current_path(projects_path)
    expect(page).to have_no_css("[data-role=issue]")
    page.go_forward

    expect(page).to have_css("[data-role=issue]", text: "INFRA-3")
    expect_every_dialog_closed_and_empty
    page.send_keys("j")
    expect(focused_row_text("issue")).to include("INFRA-3")
  end

  it "closes the Recent list after Back then Forward", :js do
    projects = seed
    visit(projects_path)
    wait_for_stimulus("keyboard-shortcuts")
    click_on("Infra")
    expect(page).to have_current_path(project_path(projects[:infra]))
    ready
    page.send_keys("o", "i")
    expect(page).to have_css("dialog[open] [data-role=palette-result]")

    page.go_back
    expect(page).to have_current_path(projects_path)
    expect(page).to have_no_css("[data-role=issue]")
    page.go_forward

    expect(page).to have_css("[data-role=issue]", text: "INFRA-3")
    expect_every_dialog_closed_and_empty
    page.send_keys("j")
    expect(focused_row_text("issue")).to include("INFRA-3")
  end

  it "closes an open dialog fully on a morph refresh with a cache", :js do
    projects = seed
    visit(project_path(projects[:infra]))
    ready
    page.send_keys("j", :enter)
    expect(page).to have_css("h1", text: "INFRA-3")
    page.go_back
    expect(page).to have_no_css("h1", text: "INFRA-3")
    page.send_keys("o", "i")
    find_field("Search Issues", exact: true).fill_in(with: "x")
    page.execute_script(<<~JS)
      window.__morphed = false
      document.addEventListener("turbo:morph", () => window.__morphed = true,
        { once: true })
      Turbo.session.refresh(document.baseURI)
    JS

    wait_for_morph
    expect(page).to have_no_css("dialog[open]")
    expect(page).to have_no_css("dialog:modal", visible: :all)
    expect(page).to have_field(
      "Search Issues", exact: true, with: "", visible: :all
    )
    expect(dialog_field_values.uniq).to eq([""])
  end
end

require "rails_helper"

RSpec.describe "Project management", type: :system do
  it "creates, edits, and deletes a project from the projects index", :js do
    user = create(:user)
    login_as(user)

    visit(projects_path)

    expect(page).to have_content("No projects yet")

    click_link("New Project")
    fill_in("Name", with: "Infra")
    fill_in("Key", with: "INF")
    click_button("Create Project")

    expect(page).to have_content("Project was successfully created.")
    expect(page).to have_css("h1", text: "Infra")
    expect(page).to have_css("div.flex", text: /Key:\s+INF\b/)

    click_link("Edit")
    fill_in("Name", with: "Homepage")
    fill_in("Key", with: "HP")
    click_button("Update Project")

    expect(page).to have_content("Project was successfully updated.")
    expect(page).to have_css("h1", text: "Homepage")
    expect(page).to have_css("div.flex", text: /Key:\s+HP\b/)

    accept_confirm { click_button("Delete") }

    expect(page).to have_content("Project was successfully deleted.")
    expect(page).to have_content("No projects yet")
  end

  it "counts a project's issues and refuses to delete it", :js do
    user = create(:user)
    project = create(:issues_project, user:, name: "Infra")
    create_list(:issue, 2, user:, project:)
    create(:issue, user:)
    login_as(user)

    visit(project_path(project))

    expect(page).to have_css("div.flex", text: /Issues:\s+2\b/)

    accept_confirm { click_button("Delete") }

    expect(page).to have_css(
      "[data-role='flash'][data-flash-type='alert']",
      text: "Project still has 2 issues. Delete them first."
    )
    expect(page).to have_css("h1", text: "Infra")
    expect(page).to have_css("div.flex", text: /Issues:\s+2\b/)
  end

  it "walks the projects with J and K and opens one with Enter", :js do
    user = create(:user)
    first = create(:issues_project, user:, name: "Alpha", key: "AA")
    create(:issues_project, user:, name: "Beta", key: "BB")
    create(:issues_project, user:, name: "Gamma", key: "GG")
    login_as(user)
    visit(projects_path)
    wait_for_stimulus("project-list")

    page.send_keys("h", "l")
    expect(focused_project).to eq("")
    page.send_keys("k")
    expect(focused_project).to eq("AA Alpha")
    page.send_keys("k")
    expect(focused_project).to eq("AA Alpha")
    page.send_keys("j", "j")
    expect(focused_project).to eq("GG Gamma")
    page.send_keys("j")
    expect(focused_project).to eq("GG Gamma")
    page.send_keys("k")
    expect(focused_project).to eq("BB Beta")
    page.send_keys("h", "l")
    expect(focused_project).to eq("BB Beta")
    page.send_keys([:shift, "j"])
    expect(focused_project).to eq("BB Beta")
    page.send_keys([:control, "j"])
    expect(focused_project).to eq("BB Beta")
    page.send_keys("j")
    expect(focused_project).to eq("GG Gamma")
    page.send_keys("k", "k", :enter)

    expect(page).to have_current_path(project_path(first))

    page.go_back

    expect(page).to have_current_path(projects_path)
    wait_for_stimulus("project-list")
    wait_for_stimulus("keyboard-shortcuts")
    expect(focused_project).to eq("")
    page.send_keys("?")
    expect(page).to have_css("dialog[aria-label='Keyboard shortcuts'][open]")
    expect(dispatch_j).to be(false)
    page.send_keys("j")
    expect(focused_project).to eq("")
    page.send_keys(:escape)
    expect(page).to have_no_css("dialog[open]")
    page.send_keys("j")
    expect(focused_project).to eq("AA Alpha")
    page.send_keys("k")
    expect(focused_project).to eq("AA Alpha")
    expect(dispatch_j).to be(true)
    expect(focused_project).to eq("BB Beta")
    mark_page
    page.send_keys("g", "i")
    expect(page).to have_no_css("body[data-reload-mark]")
    expect(page).to have_current_path(projects_path)
    expect(focused_project).to eq("")
    wait_for_stimulus("keyboard-shortcuts")
    mark_page
    page.send_keys("g", "p")
    expect(page).to have_no_css("body[data-reload-mark]")
    expect(page).to have_current_path(projects_path)
    expect(focused_project).to eq("")
  end

  it "does nothing on J and K with no projects", :js do
    errors = []
    pw.on("console", ->(m) { errors << m.text if m.type == "error" })
    login_as(create(:user))
    visit(projects_path)
    wait_for_stimulus("project-list")

    page.send_keys("j", "k")

    expect(page).to have_content("No projects yet")
    expect(focused_project).to eq("")
    expect(errors).to eq([])
  end

  it "types J and K into the command palette on the projects", :js do
    user = create(:user)
    create(:issues_project, user:, name: "Alpha", key: "AA")
    login_as(user)
    visit(projects_path)
    wait_for_stimulus("project-list")
    wait_for_stimulus("command-palette")

    page.send_keys([:meta, "k"])
    find_field("Search Issues and Projects").send_keys("jk")

    expect(page).to have_field("Search Issues and Projects", with: "jk")
    expect(focused_project).to eq("")

    page.send_keys(:escape)

    expect(page).to have_no_css("dialog[open]")
    page.send_keys("j")
    expect(focused_project).to eq("AA Alpha")
    page.send_keys("j")
    expect(focused_project).to eq("AA Alpha")
    page.send_keys("k")
    expect(focused_project).to eq("AA Alpha")
  end

  def focused_project = focused_row_text("project")

  def mark_page
    page.execute_script("document.body.dataset.reloadMark = '1'")
  end

  def dispatch_j
    page.evaluate_script(<<~JS)
      (() => {
        const event = new KeyboardEvent(
          "keydown", {key: "j", bubbles: true, cancelable: true}
        )
        document.body.dispatchEvent(event)
        return event.defaultPrevented
      })()
    JS
  end
end

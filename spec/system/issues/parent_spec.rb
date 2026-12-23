require "rails_helper"

RSpec.describe "Issue parent", type: :system do
  def open_parent_mode
    open_palette
    find("[data-palette-action]", text: /parent/i).click
    expect(page).to have_css("[data-command-palette-target=chip]")
  end

  def parent_rows
    "[data-command-palette-target=parentResults] [data-role=palette-result]"
  end

  def parent_section
    page.find("h2", text: "Parent", exact_text: true).ancestor("section")
  end

  def chip_text
    find("[data-command-palette-target=chip]").text
  end

  it "sets, changes and removes a parent from the palette", :js do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    current = create(:issue, user:, project:, title: "Current")
    first = create(:issue, user:, project:, title: "First candidate")
    second = create(:issue, user:, project:, title: "Second candidate")
    login_as(user)

    visit(issue_path(current))
    open_palette
    palette_field.fill_in(with: "parent")
    expect(page).to have_css(
      "[data-palette-action][data-active]", text: "Add parent"
    )
    expect(action_labels).to eq(["Add parent"])
    palette_field.send_keys(:enter)

    expect(chip_text).to eq("Add parent")
    expect(page).to have_no_css("[data-palette-action]")
    expect(page).to have_text("Type to search Issues")
    expect(page).to have_no_css(parent_rows)
    expect(page).to have_field("Search Issues and Projects", with: "")
    palette_field.send_keys(:backspace)
    expect(page).to have_css(
      "[data-palette-action][data-active]", text: "Create Issue"
    )
    expect(action_labels.size).to eq(8)
    find("[data-palette-action]", text: "Add parent").click
    palette_field.fill_in(with: "first")
    expect(page).to have_css(parent_rows, count: 1)
    expect(page).to have_css(
      "#{parent_rows}[data-active]", text: "First candidate"
    )
    expect(page).to have_content("Set as parent")
    expect(page).to have_no_text("Type to search Issues")
    palette_field.send_keys(:enter)

    expect(parent_section).to have_link(
      "#{first.identifier} First candidate", href: issue_path(first)
    )
    expect(page).to have_content("Set the parent to #{first.identifier}")

    expect(page).to have_css(
      "[data-palette-action='Change parent']", visible: :all
    )
    reopen_palette_after_refresh
    expect(page).to have_no_css("[data-command-palette-target=chip]")
    expect(action_labels.last(2)).to eq(["Change parent", "Add link"])
    expect(action_labels).not_to include("Add parent")
    find("[data-palette-action]", text: "Change parent").click
    expect(chip_text).to eq("Change parent")
    expect(page.evaluate_script("document.activeElement.ariaLabel")).to eq(
      "Search Issues and Projects"
    )
    palette_field.fill_in(with: "second")
    expect(page).to have_css(parent_rows, count: 1)
    find(parent_rows, text: "Second candidate").click

    expect(parent_section).to have_link(
      "#{second.identifier} Second candidate", href: issue_path(second)
    )
    expect(page).to have_content(
      "Changed the parent from #{first.identifier} to #{second.identifier}"
    )
    expect(parent_section).to have_button("Change parent")
    click_button("Remove parent")

    expect(parent_section).to have_text("None")
    expect(parent_section).to have_button("Add parent")
    expect(page).to have_content("Removed the parent #{second.identifier}")
  end

  it "flashes the refusal for a parent deleted after the palette " \
    "listed it", :js do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    current = create(:issue, user:, project:, title: "Current")
    gone = create(:issue, user:, project:, title: "Vanishing candidate")
    pw.add_init_script(script: <<~JS)
      window.visits = 0
      document.addEventListener("turbo:visit", () => { window.visits += 1 })
    JS
    login_as(user)
    visit(issue_path(current))
    open_parent_mode
    palette_field.fill_in(with: "vanishing")
    expect(page).to have_css(parent_rows, count: 1)
    gone.destroy!

    find(parent_rows, text: "Vanishing candidate").click

    expect(page).to have_css(
      "[data-flash-type=alert]", text: "Parent not found"
    )
    expect(page).to have_no_css("dialog[open]")
    expect(page.evaluate_script("window.visits")).to eq(0)
    expect(current.reload.parent_id).to be_nil
  end

  it "moves the active result with arrows and Ctrl N and P " \
    "and stops at the ends", :js do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    current = create(:issue, user:, project:, title: "Current")
    create(:issue, user:, project:, title: "Cand one")
    create(:issue, user:, project:, title: "Cand two")
    create(:issue, user:, project:, title: "Cand three")
    login_as(user)
    visit(issue_path(current))
    open_parent_mode

    palette_field.fill_in(with: "cand")
    expect(page).to have_css(parent_rows, count: 3)
    active = "#{parent_rows}[data-active]"
    expect(page).to have_css(active, text: "Cand three")
    palette_field.send_keys(:up)
    expect(page).to have_css(active, text: "Cand three")
    palette_field.send_keys(:down, :down)
    expect(page).to have_css(active, text: "Cand one")
    palette_field.send_keys(:down)
    expect(page).to have_css(active, text: "Cand one")
    palette_field.send_keys(:up)
    expect(page).to have_css(active, text: "Cand two")
    expect(page).to have_css("[data-active]", count: 1)

    palette_field.fill_in(with: "cand")
    expect(page).to have_css(active, text: "Cand three")
    page.send_keys([:control, "p"])
    expect(page).to have_css(active, text: "Cand three")
    page.send_keys([:control, "n"], [:control, "n"])
    expect(page).to have_css(active, text: "Cand one")
    page.send_keys([:control, "n"])
    expect(page).to have_css(active, text: "Cand one")
    page.send_keys([:control, "p"])
    expect(page).to have_css(active, text: "Cand two")
    expect(page).to have_css("[data-active]", count: 1)
  end

  it "opens the mode from the panel, backs out, resets on Escape, " \
    "and keeps the active action outside the mode", :js do
    user = create(:user)
    current = create(:issue, user:)
    login_as(user)
    visit(issue_path(current))
    wait_for_stimulus("command-palette")

    within("aside[aria-label='Properties panel']") do
      click_button("Add parent")
    end

    expect(page).to have_css("dialog[open][aria-label='Command palette']")
    expect(chip_text).to eq("Add parent")
    expect(page.evaluate_script("document.activeElement.ariaLabel")).to eq(
      "Search Issues and Projects"
    )
    palette_field.fill_in(with: "ab")
    palette_field.send_keys(:backspace)
    expect(palette_field.value).to eq("a")
    expect(page).to have_css("[data-command-palette-target=chip]")
    palette_field.send_keys(:backspace)
    expect(palette_field.value).to eq("")
    expect(page).to have_css("[data-command-palette-target=chip]")

    palette_field.send_keys(:backspace)

    expect(page).to have_no_css("[data-command-palette-target=chip]")
    expect(page).to have_no_text("Type to search Issues")
    expect(page).to have_css("[data-palette-action]", text: "Add parent")
    expect(page).to have_css("dialog[open]")

    find("[data-palette-action]", text: "Add parent").click
    palette_field.fill_in(with: "abc")
    palette_field.send_keys(:escape)

    expect(page).to have_no_css("dialog[open]")
    open_palette
    expect(page).to have_field("Search Issues and Projects", with: "")
    expect(page).to have_no_css("[data-command-palette-target=chip]")
    expect(page).to have_css("[data-palette-action]", text: "Add parent")

    second = "[data-palette-action='#{action_labels.second}'][data-active]"
    palette_field.send_keys(:down)
    expect(page).to have_css(second)
    palette_field.send_keys(:backspace)
    expect(page).to have_css(second)
    expect(page).to have_css("[data-active]", count: 1)
    expect(page).to have_no_css("[data-command-palette-target=chip]")

    find("[data-palette-action]", text: "Add parent").click
    expect(page).to have_text("Type to search Issues")
  end

  it "drops a reply that arrives after clearing the input or Escape", :js do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    current = create(:issue, user:, project:, title: "Current")
    create(:issue, user:, project:, title: "Slow candidate")
    login_as(user)
    visit(issue_path(current))
    open_parent_mode
    delay_fetch(matching: "parent_search")

    palette_field.fill_in(with: "slow")
    expect(page).to have_css("body[data-started='1']")
    palette_field.fill_in(with: "")
    release_fetches
    expect(page).to have_css("body[data-settled='1'][data-started='1']")

    expect(page).to have_no_css(parent_rows, visible: :all)
    expect(page).to have_text("Type to search Issues")
    palette_field.fill_in(with: "slow")
    expect(page).to have_css("body[data-started='2']")
    palette_field.send_keys(:escape)
    release_fetches
    expect(page).to have_css("body[data-settled='2']")
    open_palette

    expect(page).to have_field("Search Issues and Projects", with: "")
    expect(page).to have_no_css(parent_rows, visible: :all)

    find("[data-palette-action]", text: "Add parent").click
    palette_field.fill_in(with: "slow")
    expect(page).to have_css("body[data-started='3']")
    release_fetches

    expect(page).to have_css(parent_rows, text: "Slow candidate")
    expect(page).to have_css("body[data-settled='3']")
  end
end

require "rails_helper"

RSpec.describe "Issue links", :real_cable, type: :system do
  def mark_body
    page.execute_script("document.body.dataset.marker = 'same body'")
  end

  def body_marker
    page.evaluate_script("document.body.dataset.marker")
  end

  def link_rows
    "[data-command-palette-target=linkResults] [data-role=palette-result]"
  end

  def confirm_removal(other, &)
    accept_confirm("Remove the link to #{other.identifier}?", &)
  end

  def result_titles
    page.all(link_rows).map { it.text.lines.first.squish }
  end

  def expect_active(title)
    expect(page).to have_css("#{link_rows}[data-active]", text: title)
  end

  def pick_type_with_focus_on_select(value)
    page.execute_script(<<~JS)
      const select = document.querySelector(
        "[data-command-palette-target=linkType]"
      )
      select.focus()
      select.value = "#{value}"
      select.dispatchEvent(new Event("change", {bubbles: true}))
    JS
  end

  def chip
    find("[data-command-palette-target=linkChip]")
  end

  it "adds, refuses and removes a link in place", :js do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    current = create(:issue, user:, project:, title: "Current")
    other = create(:issue, user:, project:, title: "Searchable")
    login_as(user)

    visit(issue_path(current))
    mark_body
    open_link_mode

    expect(chip).to have_select("Link type", selected: "Blocks")
    expect(page.evaluate_script("document.activeElement.ariaLabel")).to eq(
      "Search Issues and Projects"
    )
    expect(page).to have_text("Type to search Issues")
    expect(page).to have_no_css(link_rows)
    palette_field.fill_in(with: "sea")
    expect(page).to have_css(link_rows, count: 1)
    expect(page).to have_no_text("Type to search Issues")
    select("Related", from: "Link type")
    expect(palette_field.value).to eq("sea")
    expect(page).to have_css("#{link_rows}[data-active]", text: "Searchable")
    expect(page).to have_css(
      "[data-command-palette-target=linkResults] " \
          "input[name='link[type]'][value='related']",
      visible: :all
    )
    find(link_rows, text: "Searchable").click

    expect(page).to have_no_css("dialog[open]")
    within("#issue_links") do
      expect(page).to have_css("h3", text: "Related")
      expect(page).to have_css("li", text: "#{other.identifier} Searchable")
      expect(page).to have_no_css("p", text: "No links")
    end
    expect(page).to have_css("#properties_issue_#{current.id}", count: 1)
    expect(page).to have_css("#issue_timeline", text: "Added a Related link")
    expect(body_marker).to eq("same body")

    open_link_mode
    expect(chip).to have_select("Link type", selected: "Blocks")
    palette_field.fill_in(with: "sea")
    expect(page).to have_css(link_rows, count: 1)
    create(:issues_link, source_issue: current, target_issue: other)
    find(link_rows, text: "Searchable").click

    expect(page).to have_no_css("dialog[open]")
    expect(page).to have_css(
      "[data-flash-type='alert']",
      text: "Issue already has a link of this type"
    )

    mark_body
    dismiss_confirm("Remove the link to #{other.identifier}?") do
      first(:button, "Remove link to #{other.identifier}").click
    end
    expect(page).to have_css("#issue_links li", count: 2)
    expect(body_marker).to eq("same body")
    confirm_removal(other) do
      first(:button, "Remove link to #{other.identifier}").click
    end
    expect(page).to have_css("#issue_links li", count: 1)
    expect(body_marker).to eq("same body")
    accept_confirm { click_button("Remove link to #{other.identifier}") }
    expect(page).to have_css("#issue_links p", text: "No links")
    expect(page).to have_css("#issue_timeline", text: "Removed a Related link")
  end

  it "starts link mode from the action list and the keyboard", :js do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    current = create(:issue, user:, project:, title: "Current")
    create(:issue, user:, project:, title: "Cand one")
    create(:issue, user:, project:, title: "Cand two")
    create(:issue, title: "Cand theirs")
    login_as(user)

    visit(issue_path(current))
    open_palette
    expect(page).to have_no_css("[data-command-palette-target=linkChip]")
    palette_field.fill_in(with: "link")
    expect(action_labels).to eq(["Add link"])
    palette_field.send_keys(:enter)

    expect(chip).to have_select("Link type", selected: "Blocks")
    expect(page).to have_no_css("[data-palette-action]")
    expect(page).to have_field("Search Issues and Projects", with: "")
    palette_field.fill_in(with: "cand")
    expect(page).to have_css(link_rows, count: 2)
    first, second = result_titles
    expect_active(first)
    palette_field.send_keys(:down)
    expect_active(second)
    palette_field.send_keys(:up)
    expect_active(first)
    palette_field.send_keys([:control, "j"])
    expect_active(second)
    palette_field.send_keys([:control, "k"])
    expect_active(first)
    palette_field.send_keys([:control, "n"])
    expect_active(second)
    palette_field.send_keys([:control, "p"])
    expect_active(first)
    palette_field.send_keys(:backspace)
    expect(page).to have_field("Search Issues and Projects", with: "can")
    expect(chip).to be_visible
    palette_field.fill_in(with: "")
    expect(page).to have_text("Type to search Issues")
    expect(page).to have_no_css(link_rows)
    palette_field.send_keys(:backspace)
    expect(page).to have_no_css("[data-command-palette-target=linkChip]")
    expect(action_labels.size).to eq(8)

    find("[data-palette-action]", text: "Add link").click
    select("Duplicate of", from: "Link type")
    palette_field.fill_in(with: "cand")
    expect(page).to have_css(link_rows, count: 2)
    first, second = result_titles
    expect_active(first)
    palette_field.send_keys(:down)
    expect_active(second)
    palette_field.send_keys(:enter)

    expect(page).to have_no_css("dialog[open]")
    within("#issue_links") do
      expect(page).to have_css("h3", text: "Duplicate of")
      expect(page).to have_css("li", text: second)
      expect(page).to have_no_css("li", text: first)
    end
    open_link_mode
    expect(chip).to have_select("Link type", selected: "Blocks")
  end

  it "leaves link mode on Escape and never reopens from the cache", :js do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    current = create(:issue, user:, project:, title: "Current")
    create(:issue, user:, project:, title: "Cand one")
    login_as(user)

    visit(issue_path(current))
    open_link_mode
    select("Related", from: "Link type")
    palette_field.fill_in(with: "cand")
    expect(page).to have_css(link_rows, count: 1)
    page.send_keys(:escape)
    expect(page).to have_no_css("dialog[open]")

    open_link_mode
    expect(chip).to have_select("Link type", selected: "Blocks")
    expect(page).to have_field("Search Issues and Projects", with: "")
    expect(page).to have_no_css(link_rows)
    expect(Issues::Link.count).to eq(0)
    select("Related", from: "Link type")
    chip.find("select").send_keys(:escape)
    expect(page).to have_no_css("dialog[open]")

    open_palette
    expect(page).to have_no_css("[data-command-palette-target=linkChip]")
    expect(action_labels.size).to eq(8)
    expect(page).to have_field("Search Issues and Projects", with: "")
    find("[data-palette-action]", text: "Add link").click
    expect(chip).to have_select("Link type", selected: "Blocks")
    select("Related", from: "Link type")
    palette_field.fill_in(with: "cand")
    expect(page).to have_css(link_rows, count: 1)
    page.execute_script("Turbo.visit(#{projects_path.to_json})")
    expect(page).to have_current_path(projects_path)
    page.go_back

    expect(page).to have_current_path(issue_path(current))
    expect(page).to have_css("#issue_links li, #issue_links p")
    expect(page).to have_no_css("dialog[open]")
    expect(page).to have_no_css(
      "[data-command-palette-target=linkChip]:not([hidden])"
    )
    expect(page).to have_no_css(link_rows)
    expect(page.evaluate_script("document.querySelector('dialog').open")).to(
      be(false)
    )
  end

  it "narrows the results by the chosen type", :js do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    current = create(:issue, user:, project:, title: "Current")
    blocked = create(:issue, user:, project:, title: "Match blocked")
    create(:issue, user:, project:, title: "Match plain")
    create(:issues_link, source_issue: current, target_issue: blocked)
    login_as(user)

    visit(issue_path(current))
    open_link_mode
    palette_field.fill_in(with: "match")
    expect(page).to have_css(link_rows, count: 1)
    expect(page).to have_no_css(link_rows, text: "Match blocked")
    select("Related", from: "Link type")

    expect(page).to have_css(link_rows, count: 2)
    expect(page).to have_css("#{link_rows}[data-active]", count: 1)
    palette_field.send_keys(:down)
    select("Blocked by", from: "Link type")
    expect(page).to have_css(link_rows, count: 1)
    expect(page).to have_css("#{link_rows}[data-active]", text: "Match plain")
    palette_field.fill_in(with: "")
    select("Related", from: "Link type")
    expect(page).to have_text("Type to search Issues")
    expect(page).to have_no_css(link_rows)
    pick_type_with_focus_on_select("duplicate_of")
    expect(chip).to have_select("Link type", selected: "Duplicate of")
    page.send_keys("mat")
    expect(page).to have_field("Search Issues and Projects", with: "mat")
    expect(page).to have_css(link_rows, count: 2)
  end

  it "keeps a band with two rows and drops a band with one", :js do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    current = create(:issue, user:, project:, title: "Current")
    one = create(:issue, user:, project:, title: "Blocked one")
    two = create(:issue, user:, project:, title: "Blocked two")
    rel = create(:issue, user:, project:, title: "Related one")
    create(:issues_link, source_issue: current, target_issue: one)
    create(:issues_link, source_issue: current, target_issue: two)
    create(:issues_link, :related, source_issue: current, target_issue: rel)
    login_as(user)

    visit(issue_path(current))
    confirm_removal(one) do
      click_button("Remove link to #{one.identifier}")
    end
    expect(page).to have_no_css("#issue_links li", text: "Blocked one")
    expect(page).to have_css("#issue_links h3", text: "Blocks")
    expect(page).to have_css("#issue_links li", text: "Blocked two")
    confirm_removal(rel) do
      click_button("Remove link to #{rel.identifier}")
    end

    expect(page).to have_no_css("#issue_links li", text: "Related one")
    expect(page).to have_no_css("#issue_links h3", text: "Related")
    expect(page).to have_css("#issue_links h3", text: "Blocks")
    expect(page).to have_css("#issue_timeline", text: "Removed a Related link")
  end

  it "shows a Blocked by pick on both pages", :js do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    a = create(:issue, user:, project:, title: "Issue A")
    b = create(:issue, user:, project:, title: "Issue B")
    login_as(user)

    visit(issue_path(b))
    expect(page).to have_css("turbo-cable-stream-source[connected]")
    expect(page).to have_css("#issue_links p", text: "No links")
    using_session(:a_page) do
      login_as(user)
      visit(issue_path(a))
      expect(page).to have_css("#issue_links p", text: "No links")
      link_through_palette("Issue B", "Issue B", type: "Blocked by")
      expect(page).to have_css(
        "#issue_links h3 + ul li", text: "#{b.identifier} Issue B"
      )
      expect(page).to have_css("#issue_links h3", text: "Blocked by")
    end

    expect(page).to have_css("#issue_links h3", text: "Blocks")
    expect(page).to have_css("#issue_links li", text: "#{a.identifier} Issue A")
    visit(issue_path(b))
    expect(page).to have_css("#issue_links h3", text: "Blocks")
  end
end

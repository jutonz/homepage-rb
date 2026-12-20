require "rails_helper"

RSpec.describe "Issue Label menu shortcut", type: :system do
  def open_page(issue)
    login_as(issue.user)
    visit(issue_path(issue))
    wait_for_stimulus("label-menu")
    wait_for_stimulus("keyboard-shortcuts")
  end

  it "opens with l from the page body and closes with Escape", :js do
    user = create(:user)
    create(:issues_label, user:, name: "Bug")
    issue = create(:issue, user:)
    open_page(issue)

    page.send_keys("l")

    expect(page).to have_field("Filter labels", focused: true)
    expect(menu_open?("label-menu")).to be(true)
    page.send_keys("l")
    expect(find_field("Filter labels").value).to eq("l")
    expect(menu_open?("label-menu")).to be(true)
    page.send_keys(:escape)
    expect(page).to have_no_field("Filter labels")
    expect(page).to have_button("Change labels", focused: true)
  end

  it "opens with l when the user has no Labels", :js do
    issue = create(:issue)
    open_page(issue)

    page.send_keys("l")

    expect(page).to have_text("No Labels yet.")
    expect(page).to have_field("Filter labels", focused: true)
  end

  it "ignores l in a text field, with a modifier, or under a dialog", :js do
    issue = create(:issue)
    open_page(issue)
    find_field("Comment").click
    page.send_keys("l")
    expect(find_field("Comment").value).to eq("l")
    expect(menu_open?("label-menu")).to be(false)
    find("h1").click

    [:shift, :control, :meta, :alt].each do |modifier|
      page.send_keys([modifier, "l"])
    end
    expect(menu_open?("label-menu")).to be(false)
    page.send_keys("?")
    expect(page).to have_css("dialog[open]")
    page.send_keys("l")
    expect(menu_open?("label-menu")).to be(false)
    page.send_keys(:escape)
    expect(page).to have_no_css("dialog[open]")

    hold("l", downs: 1)
    expect(page).to have_field("Filter labels", focused: true)
    page.send_keys(:escape)
    expect(page).to have_no_field("Filter labels")
    hold("l", downs: 1)
    expect(page).to have_field("Filter labels", focused: true)
    expect(find_field("Filter labels").value).to eq("")
  end

  it "switches from the Status menu rows but not its Filter input", :js do
    issue = create(:issue)
    open_page(issue)
    page.send_keys("s")
    expect(page).to have_field("Filter statuses", focused: true)

    page.send_keys("l")

    expect(find_field("Filter statuses").value).to eq("l")
    expect(menu_open?("label-menu")).to be(false)
    find_field("Filter statuses").fill_in(with: "")
    page.send_keys(:down)
    expect(page.evaluate_script("document.activeElement.tagName"))
      .to eq("BUTTON")
    page.send_keys("l")
    expect(page).to have_field("Filter labels", focused: true)
    expect(menu_open?("status-menu")).to be(false)
    expect(menu_open?("label-menu")).to be(true)
  end

  it "opens nothing on the edit Issue page", :js do
    issue = create(:issue)
    login_as(issue.user)
    visit(edit_issue_path(issue))
    wait_for_stimulus("keyboard-shortcuts")

    find("h1").click
    page.send_keys("l")

    expect(page).to have_no_field("Filter labels")
    expect(page).to have_current_path(edit_issue_path(issue))
  end

  it "keeps l moving to the next column on the Board", :js do
    user = create(:user)
    project = create(:issues_project, user:)
    first = create(:issue, user:, project:, status: :backlog)
    second = create(:issue, user:, project:, status: :ready)
    login_as(user)
    visit(project_path(project))
    wait_for_stimulus("issue-board")
    wait_for_stimulus("keyboard-shortcuts")
    page.execute_script(
      "document.querySelector(\"[data-issue-id='#{first.id}']\").focus()"
    )

    page.send_keys("l")

    expect(page.evaluate_script("document.activeElement.dataset.issueId"))
      .to eq(second.id.to_s)
    expect(page).to have_no_field("Filter labels")
  end

  it "acts once for a held l from the body and for a held l outside", :js do
    user = create(:user)
    create(:issues_label, user:, name: "Bug")
    issue = create(:issue, user:)
    open_page(issue)

    hold("l")

    expect(menu_open?("label-menu")).to be(true)
    expect(find_field("Filter labels", focused: true).value).to eq("llll")
    page.send_keys(:escape)
    expect(page).to have_no_field("Filter labels")
    click_button("Change labels")
    expect(page).to have_field("Filter labels", focused: true)
    page.execute_script(
      "document.querySelector('[aria-label=\"Change status\"]').focus()"
    )
    expect(menu_open?("label-menu")).to be(true)
    hold("l")
    expect(menu_open?("label-menu")).to be(false)
  end
end

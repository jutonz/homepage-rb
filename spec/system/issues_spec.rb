require "rails_helper"

RSpec.describe "Issue management", type: :system do
  it "creates, edits, and deletes an issue from a project", :js do
    user = create(:user)
    create(:issues_project, user:, name: "Homepage", key: "HOME")
    create(:issues_project, user:, name: "Infra", key: "INFRA")
    login_as(user)

    visit(home_path)
    click_link("View Projects")
    click_link("Homepage")

    expect(page).to have_css("[data-role=board-column]", count: 6)
    expect(page).to have_no_css("[data-role=issue]")

    click_link("New Issue")

    fill_in("Title", with: "Fix the login bug")
    fill_in("Description", with: "## Steps\n\n- reproduce")
    click_button("Create Issue")

    expect(page).to have_content("Issue was successfully created.")
    expect(page).to have_css("h1", text: "HOME-1 Fix the login bug")
    expect(page).to have_css(".prose h2", text: "Steps")
    expect(page).to have_css(".prose li", text: "reproduce")

    click_link("Edit")
    expect(page).to have_field("Description", with: "## Steps\n\n- reproduce")
    fill_in("Title", with: "Fix the signup bug")
    select("Infra", from: "Project")
    fill_in("Description", with: "New steps")
    click_button("Update Issue")

    expect(page).to have_content("Issue was successfully updated.")
    expect(page).to have_css("h1", text: "INFRA-1 Fix the signup bug")
    expect(page).to have_content("New steps")

    click_link("Infra")

    expect(page).to have_css(
      "[data-role=issue]", text: "INFRA-1 Fix the signup bug"
    )

    find("[data-role=issue]").click

    expect(page).to have_css("h1", text: "INFRA-1 Fix the signup bug")

    accept_confirm { click_button("Delete") }

    expect(page).to have_content("Issue was successfully deleted.")
    expect(page).to have_css("h1", text: "Infra")
    expect(page).to have_css("[data-role=board-column]", count: 6)
    expect(page).to have_no_css("[data-role=issue]")
  end

  it "asks me to create a project first when I have none" do
    user = create(:user)
    login_as(user)

    visit(new_issue_path)

    expect(page).to have_content("Create a project first")
    expect(page).to have_link("New Project", href: new_project_path)
    expect(page).not_to have_field("Title")
  end
end

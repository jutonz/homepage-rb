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
    fill_in("Description", with: "New steps")
    click_button("Update Issue")

    expect(page).to have_content("Issue was successfully updated.")
    expect(page).to have_css("h1", text: "HOME-1 Fix the signup bug")
    expect(page).to have_content("New steps")

    within("div.text-md") { click_link("Homepage") }

    expect(page).to have_css(
      "[data-role=issue]", text: "HOME-1 Fix the signup bug"
    )

    find("[data-role=issue]").click

    expect(page).to have_css("h1", text: "HOME-1 Fix the signup bug")

    accept_confirm { click_button("Delete") }

    expect(page).to have_content("Issue was successfully deleted.")
    expect(page).to have_css("h1", text: "Homepage")
    expect(page).to have_css("[data-role=board-column]", count: 6)
    expect(page).to have_no_css("[data-role=issue]")
  end
end

require "rails_helper"

RSpec.describe "Issue parent", type: :system do
  def search_for(text)
    wait_for_stimulus("auto-submit-form")
    fill_in("Find a Parent Issue", with: text)
  end

  def parent_section
    page.find("h2", text: "Parent", exact_text: true).ancestor("section")
  end

  it "sets, changes and removes a parent in place", :js do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    current = create(:issue, user:, project:, title: "Current")
    first = create(:issue, user:, project:, title: "First candidate")
    second = create(:issue, user:, project:, title: "Second candidate")
    login_as(user)

    visit(issue_path(current))
    search_for("first")
    within("#issue_parent_search_results") do
      expect(page).to have_button("#{first.identifier} First candidate")
      expect(page).to have_content("Set as parent")
      expect(page).not_to have_button(second.identifier, exact: false)
    end
    click_button("#{first.identifier} First candidate")

    expect(parent_section).to have_link(
      "#{first.identifier} First candidate", href: issue_path(first)
    )
    expect(page).to have_content("Set the parent to #{first.identifier}")
    expect(page).not_to have_css("#issue_parent_search_results button")

    search_for("second")
    click_button("#{second.identifier} Second candidate")

    expect(parent_section).to have_link(
      "#{second.identifier} Second candidate", href: issue_path(second)
    )
    expect(page).to have_content(
      "Changed the parent from #{first.identifier} to #{second.identifier}"
    )

    click_button("Remove parent")

    expect(parent_section).to have_text("None")
    expect(page).to have_content("Removed the parent #{second.identifier}")
    expect(current.reload.parent_id).to be_nil
  end
end

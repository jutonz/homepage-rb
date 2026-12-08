require "rails_helper"

RSpec.describe "Issue Timeline", type: :system do
  def mark_body
    page.execute_script("document.body.dataset.marker = 'same body'")
  end

  def body_marker
    page.evaluate_script("document.body.dataset.marker")
  end

  def sign_in_and_open(issue)
    login_as(issue.user)
    visit(issue_path(issue))
    wait_for_stimulus("submit-shortcut")
  end

  it "adds, previews, edits, cancels and deletes a Comment in place", :js do
    issue = create(:issue)
    sign_in_and_open(issue)
    mark_body

    expect(page).to have_text("No activity yet.")
    click_button("Comment")
    expect(page).to have_text("Body can't be blank")
    expect(Issues::Comment.count).to eq(0)

    fill_in("Comment", with: "A **bold** note")
    within("#new_comment") { click_button("Preview") }
    expect(page).to have_css("#new_comment_body_preview strong", text: "bold")
    within("#new_comment") { click_button("Write") }
    click_button("Comment")

    within("#issue_timeline") do
      expect(page).to have_css("li strong", text: "bold")
      expect(page).not_to have_text("No activity yet.")
      expect(page).not_to have_text("edited")
      expect(page).to have_field("Comment", with: "")
    end
    expect(body_marker).to eq("same body")

    click_link("Edit comment")
    within("li turbo-frame") do
      fill_in("comment[body]", with: "")
      click_button("Save")
      expect(page).to have_text("Body can't be blank")
      fill_in("comment[body]", with: "Changed")
      click_link("Cancel")
    end
    expect(page).to have_css("li strong", text: "bold")
    expect(page).not_to have_css("li textarea")

    click_link("Edit comment")
    within("li turbo-frame") do
      fill_in("comment[body]", with: "Changed")
      click_button("Save")
    end
    within("#issue_timeline li") do
      expect(page).to have_text("Changed")
      expect(page).to have_text("edited")
    end
    expect(body_marker).to eq("same body")

    dismiss_confirm("Delete this comment?") do
      click_button("Delete comment")
    end
    expect(page).to have_css("#issue_timeline li", text: "Changed")
    accept_confirm("Delete this comment?") do
      click_button("Delete comment")
    end
    expect(page).not_to have_css("#issue_timeline li")
    expect(page).to have_css("#issue_timeline", text: "No activity yet.")
    expect(body_marker).to eq("same body")
    expect(Issues::Comment.count).to eq(0)
    expect(Issues::ActivityEntry.count).to eq(0)

    fill_in("Comment", with: "Shortcut note")
    find("#new_comment_body").send_keys([:control, :enter])
    expect(page).to have_css("#issue_timeline li", text: "Shortcut note")
    expect(page).not_to have_text("No activity yet.")
  end

  it "shows a new link entry without a page load", :js do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    current = create(:issue, user:, project:, title: "Current")
    other = create(:issue, user:, project:, title: "Searchable")
    sign_in_and_open(current)
    wait_for_stimulus("auto-submit-form")
    mark_body

    fill_in("Find an Issue to link", with: "sea")
    click_button("#{other.identifier} Searchable")

    within("#issue_timeline") do
      expect(page).to have_text("Added a Blocks link to #{other.identifier}")
    end
    expect(body_marker).to eq("same body")
  end

  it "titles each time with the exact time in the browser zone", :js do
    issue = create(:issue)
    create(
      :issues_comment, issue:, created_at: Time.utc(2026, 12, 8, 18, 28)
    )
    driven_by(:playwright_tokyo)

    login_as(issue.user)
    visit(issue_path(issue))
    wait_for_stimulus("local-time")

    title = find("#issue_timeline time")[:title]
    expect(title).to include("Dec 9, 2026")
    expect(title).to include("3:28")
    expect(title).to include("GMT+9")
    expect(find("#issue_timeline time").text).to end_with("ago")
  end
end

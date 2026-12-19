require "rails_helper"

RSpec.describe "Issue Timeline", type: :system do
  def mark_body
    page.execute_script("document.body.dataset.marker = 'same body'")
  end

  def body_marker
    page.evaluate_script("document.body.dataset.marker")
  end

  def open_menu(item)
    item.hover
    within(item) { click_button("Comment actions") }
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
    rest = computed_style(find("form#new_comment"), "borderTopColor")

    click_button("Comment")
    expect(page).to have_text("Body can't be blank")
    page.execute_script("document.forms.new_comment.dataset.stale = 'yes'")
    click_button("Comment")
    expect(page).to have_no_css("form#new_comment[data-stale]")
    expect(page).to have_css("form#new_comment", count: 1)
    expect(page).to have_no_css("*:has(> form#new_comment).rounded-lg")
    expect(page).to have_css("form#new_comment p.text-red-600", count: 1)
    expect(Issues::Comment.count).to eq(0)

    within("#new_comment") { click_button("Preview") }
    expect(page).to have_css("#new_comment", text: "Nothing to preview.")
    within("#new_comment") { click_button("Write") }

    fill_in("Comment", with: "A **bold** note\n\nsecond\n\nthird")
    find("#new_comment_body").click
    focused = computed_style(find("form#new_comment"), "borderTopColor")
    write_height = offset_height(find("form#new_comment"))
    within("#new_comment") { click_button("Preview") }
    expect(page).to have_css("#new_comment_body_preview strong", text: "bold")
    card = find("form#new_comment")
    expect(focused).not_to eq(rest)
    expect(offset_height(card)).to eq(write_height)
    expect(find_button("Preview")["aria-selected"]).to eq("true")
    expect(find_button("Write")["aria-selected"]).to eq("false")
    within("#new_comment") { click_button("Write") }
    click_button("Comment")

    within("#issue_timeline") do
      expect(page).to have_css("li strong", text: "bold")
      expect(page).not_to have_text("edited")
      expect(page).to have_field("Comment", with: "")
    end
    expect(body_marker).to eq("same body")
    expect(page).to have_css("#issue_timeline", count: 1)
    expect(page).to have_css("#timeline_issue_#{issue.id}", count: 1)

    item = find("#issue_timeline li")
    expect(item).to have_no_link("Edit comment")
    fill_in("Comment", with: "Other note")
    click_button("Comment")
    other = find("#issue_timeline li", text: "Other note")
    other_text = other.text
    open_menu(item)
    within(item) { click_link("Edit comment") }
    expect(item).to have_no_button("Comment actions", visible: :all)
    expect(item[:class]).to include("border")
    form = item.find("form:has(textarea)")
    expect(computed_style(form, "borderTopWidth")).to eq("0px")
    within(item.find("turbo-frame")) do
      fill_in("comment[body]", with: "")
      click_button("Save")
      expect(page).to have_text("Body can't be blank")
      fill_in("comment[body]", with: "Changed")
      click_link("Cancel")
    end
    expect(page).to have_css("li strong", text: "bold")
    expect(page).not_to have_css("li textarea")
    expect(item[:class]).to include("border")
    expect(item).to have_text(issue.user.email)

    open_menu(item)
    within(item) { click_link("Edit comment") }
    within(item.find("turbo-frame")) do
      fill_in("comment[body]", with: "Changed **new**")
      click_button("Preview")
      expect(page).to have_css("strong", text: "new")
      expect(find_button("Preview")["aria-selected"]).to eq("true")
      click_button("Write")
      expect(find_button("Write")["aria-selected"]).to eq("true")
      find("textarea").send_keys([:control, :enter])
    end
    within(item) do
      expect(page).to have_no_css("textarea")
      expect(page).to have_css("strong", text: "new")
      expect(page).to have_text("Changed")
      expect(page).to have_text("edited")
    end
    expect(other.text).to eq(other_text)
    expect(other).to have_no_text("edited")
    expect(body_marker).to eq("same body")

    open_menu(item)
    dismiss_confirm("Delete this comment?") do
      within(item) { click_button("Delete comment") }
    end
    expect(page).to have_css("#issue_timeline li", text: "Changed")
    expect(page).to have_css(":popover-open", visible: :all)
    accept_confirm("Delete this comment?") do
      within(item) { click_button("Delete comment") }
    end
    expect(page).to have_no_css("#issue_timeline li", text: "Changed")
    expect(page).to have_css("#issue_timeline li", count: 1)
    expect(other.text).to eq(other_text)
    expect(body_marker).to eq("same body")
    expect(Issues::Comment.count).to eq(1)
    expect(Issues::ActivityEntry.count).to eq(0)

    fill_in("Comment", with: "Shortcut note")
    find("#new_comment_body").send_keys([:control, :enter])
    expect(page).to have_css("#issue_timeline li", text: "Shortcut note")

    [1, 0].each do |remaining|
      item = find("#issue_timeline li", match: :first)
      open_menu(item)
      accept_confirm("Delete this comment?") do
        within(item) { click_button("Delete comment") }
      end
      expect(page).to have_css("#issue_timeline li", count: remaining)
    end
    expect(page).to have_css("#issue_timeline", count: 1)
    expect(page).to have_css("#timeline_issue_#{issue.id}", visible: :hidden)
    expect(page).to have_no_css(
      "#timeline_issue_#{issue.id} li", visible: :all
    )
    expect(Issues::Comment.count).to eq(0)
  end

  it "opens one menu at a time and closes it on Escape", :js do
    issue = create(:issue)
    first = create(:issues_comment, issue:, body: "First")
    second = create(:issues_comment, issue:, body: "Second")
    sign_in_and_open(issue)
    first_item = find("##{Issues::CommentComponent.item_id(first)}")
    second_item = find("##{Issues::CommentComponent.item_id(second)}")

    open_menu(first_item)
    expect(first_item).to have_link("Edit comment")
    expect(second_item).to have_no_link("Edit comment")
    find("#issue_timeline h2").click
    expect(first_item).to have_no_link("Edit comment")
    open_menu(first_item)
    expect(first_item).to have_link("Edit comment")
    open_menu(second_item)
    expect(second_item).to have_link("Edit comment")
    expect(first_item).to have_no_link("Edit comment")
    find("body").send_keys(:escape)
    expect(second_item).to have_no_link("Edit comment")
    expect(page).to have_button("Comment actions", visible: :all, count: 2)
  end

  it "shows the actions button to keyboard focus and opens it with Enter",
    :js do
    issue = create(:issue)
    comment = create(:issues_comment, issue:)
    sign_in_and_open(issue)
    item = find("##{Issues::CommentComponent.item_id(comment)}")
    expect(item).to have_no_button("Comment actions")

    find("#issue_timeline h2").click
    page.send_keys(:tab)
    expect(item).to have_button("Comment actions", focused: true)
    page.send_keys(:enter)

    expect(item).to have_link("Edit comment")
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
    at = Time.utc(2026, 12, 8, 18, 28)
    create(:issues_activity_entry, :created, issue:, created_at: at)
    create(:issues_comment, issue:, created_at: at + 1.minute)
    driven_by(:playwright_tokyo)

    login_as(issue.user)
    visit(issue_path(issue))
    wait_for_stimulus("local-time")

    expect(page).to have_css("#issue_timeline li", count: 2)
    created = find("#issue_timeline li", text: "Created the Issue")
    title = created.find("time")[:title]
    expect(title).to include("Dec 9, 2026")
    expect(title).to include("3:28")
    expect(title).to include("GMT+9")
    expect(created.find("time").text).to end_with("ago")
    comment_time = find("#issue_timeline li", text: "Comment").find("time")
    expect(comment_time[:title]).to include("3:29")
    expect(comment_time[:title]).to include("GMT+9")
  end
end

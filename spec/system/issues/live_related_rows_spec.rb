require "rails_helper"

RSpec.describe "Live Sub-issue and link rows",
  :js, :real_cable, type: :system do
  def open_issue(issue)
    login_as(issue.user)
    visit(issue_path(issue))
    expect(page).to have_css("turbo-cable-stream-source[connected]")
  end

  def change(issue, **attributes)
    issue.update!(**attributes)
    Issues::Broadcaster.issue_changed(issue)
  end

  def sub_issues(parent) = "#sub_issues_issue_#{parent.id}"

  def link_rows(issue) = "#link_rows_issue_#{issue.id}"

  it "keeps the Sub-issues of a Parent in step with its Sub-issues" do
    user = create(:user)
    project = create(:issues_project, user:)
    parent = create(:issue, user:, project:)
    other_parent = create(:issue, user:, project:)
    child = create(:issue, user:, project:, parent:, title: "Old title")
    sibling = create(:issue, user:, project:, parent:, title: "Sibling")
    unrelated = create(:issue, user:, project:)
    create(:issues_link, :related, source_issue: sibling,
      target_issue: unrelated)
    using_session(:sibling_page) do
      open_issue(sibling)
      expect(page).to have_css("#{link_rows(sibling)} li", count: 1)
    end
    open_issue(parent)
    expect(page).to have_css(sub_issues(parent), text: "Old title")

    change(child, title: "<b>&New", status: :done)

    expect(page).to have_css(sub_issues(parent), text: "<b>&New")
    expect(page).to have_css(sub_issues(parent), text: "1 of 2 closed")
    expect(page).to have_no_css("#{sub_issues(parent)} b")

    change(child, parent: other_parent)

    expect(page).to have_no_css(sub_issues(parent), text: "<b>&New")
    expect(page).to have_css(sub_issues(parent), text: "0 of 1 closed")

    change(sibling, parent: nil)

    expect(page).to have_no_css(sub_issues(parent))
    expect(page).to have_css(
      "#sub_issues_container_issue_#{parent.id}", visible: :all
    )
    expect(page).to have_no_text("Sub-issues")

    using_session(:child_page) do
      open_issue(child)
      within("aside") { click_button("Change parent") }
      find_field("Search Issues and Projects").fill_in(with: parent.title)
      find(
        "[data-command-palette-target=parentResults] " \
          "[data-role=palette-result]",
        text: parent.title
      ).click
      expect(page).to have_css("aside", text: parent.identifier)
    end

    expect(page).to have_css(sub_issues(parent), text: "<b>&New")
    expect(page).to have_css(
      "#{sub_issues(parent)} li#sub_issue_row_issue_#{child.id}", count: 1
    )
    using_session(:sibling_page) do
      expect(page).to have_css("#{link_rows(sibling)} li", count: 1)
      expect(page).to have_no_css("#sub_issues_issue_#{sibling.id}")
    end
  end

  it "keeps the link rows and the No links line in step" do
    user = create(:user)
    project = create(:issues_project, user:)
    viewed = create(:issue, user:, project:)
    other = create(:issue, user:, project:, title: "Other one")
    found = create(:issue, user:, project:, title: "Findable")
    deleted = create(:issue, user:, project:, title: "Doomed")
    open_issue(viewed)
    expect(page).to have_css("#{link_rows(viewed)} p", text: "No links")

    create(:issues_link, :related, source_issue: other,
      target_issue: viewed)
    Issues::Broadcaster.link_changed(other, viewed)

    expect(page).to have_css("#{link_rows(viewed)} h3", text: "Related")
    expect(page).to have_css("#{link_rows(viewed)} li", text: "Other one")
    expect(page).to have_no_css("#{link_rows(viewed)} p")

    change(other, title: "<i>&Renamed", status: :in_review)

    expect(page).to have_css("#{link_rows(viewed)} li", text: "<i>&Renamed")
    expect(page).to have_css("#{link_rows(viewed)} li", text: "In Review")
    expect(page).to have_no_css("#{link_rows(viewed)} i")

    link_through_palette("Find", "Findable")

    expect(page).to have_css("#{link_rows(viewed)} li", text: "Findable")
    change(found, title: "Findable again")
    expect(page).to have_css("#{link_rows(viewed)} li", text: "again")
    expect(page).to have_css("#{link_rows(viewed)} li", count: 2)

    using_session(:second_tab) do
      open_issue(viewed)
      expect(page).to have_css("#{link_rows(viewed)} li", count: 2)
    end

    accept_confirm { click_button("Remove link to #{other.identifier}") }

    expect(page).to have_no_css("#{link_rows(viewed)} li", text: "Renamed")
    expect(page).to have_css("#{link_rows(viewed)} li", count: 1)
    using_session(:second_tab) do
      expect(page).to have_no_css("#{link_rows(viewed)} li", text: "Renamed")
      expect(page).to have_css("#{link_rows(viewed)} li", count: 1)
    end

    create(:issues_link, :related, source_issue: deleted,
      target_issue: viewed)
    Issues::Broadcaster.link_changed(deleted, viewed)
    expect(page).to have_css("#{link_rows(viewed)} li", text: "Doomed")
    Issues::Broadcaster.issue_deleted(deleted) { deleted.destroy! }

    expect(page).to have_no_css("#{link_rows(viewed)} li", text: "Doomed")
    expect(page).to have_css("#{link_rows(viewed)} li", count: 1)
    Issues::Link.touching(viewed).destroy_all
    Issues::Broadcaster.link_changed(found, viewed)

    expect(page).to have_css("#{link_rows(viewed)} p", text: "No links")
    expect(page).to have_no_css("#{link_rows(viewed)} li")
  end
end

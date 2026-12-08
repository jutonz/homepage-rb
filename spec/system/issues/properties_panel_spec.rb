require "rails_helper"

RSpec.describe "Issue properties panel", type: :system do
  def scrolls_sideways?
    page.evaluate_script(
      "document.documentElement.scrollWidth > " \
      "document.documentElement.clientWidth"
    )
  end

  it "copies the branch name to the clipboard", :js do
    user = create(:user)
    issue = create(:issue, user:, project_key: "INFRA")
    login_as(user)
    playwright.context.grant_permissions(
      ["clipboard-read", "clipboard-write"]
    )

    visit(issue_path(issue))
    within("aside") { click_button("Copy") }

    expect(page).to have_button("Copied")
    expect(playwright.evaluate("() => navigator.clipboard.readText()"))
      .to eq(issue.branch_name)
  end

  it "fits a phone without sideways scroll", :js do
    user = create(:user)
    project = create(:issues_project, user:, key: "A" * 30)
    issue = create(:issue, :with_labels, :with_pr_url, user:, project:)
    other = create(:issue, user:, project:)
    create(:issues_link, source_issue: issue, target_issue: other)
    login_as(user)
    playwright.viewport_size = {width: 320, height: 900}

    visit(issue_path(issue))

    expect(page).to have_css("aside [data-role=branch-name] code")
    expect(page).to have_css("#issue_links li", text: other.identifier)
    expect(page).to have_field("Find an Issue to link")
    expect(scrolls_sideways?).to be(false)
  end
end

require "rails_helper"

RSpec.describe Issues::OpenIssueSearchesController do
  it "redirects a signed-out visitor to sign in" do
    get(open_issue_search_path(query: "a"))

    expect(response).to redirect_to(new_session_path)
  end

  it "lists my open matching Issues in a frame" do
    me, them = create_pair(:user)
    project = create(:issues_project, user: me, key: "LA")
    issue = create(:issue, user: me, project:, title: "Login broken")
    create(:issue, user: me, project:, title: "Login done", status: :done)
    create(:issue, user: them, title: "Login theirs")
    login_as(me)

    get(open_issue_search_path(query: "login"))

    expect(response).to be_successful
    expect(page).to have_link(
      "#{issue.identifier} Login broken", href: issue_path(issue)
    )
    expect(page).not_to have_content("theirs")
    expect(page).not_to have_content("done")
    expect(response.body).not_to include("<html")
  end

  it "shows the empty message with the query escaped" do
    login_as(create(:user))

    get(open_issue_search_path(query: "<b>x</b>"))

    expect(response.body).to include("match \"&lt;b&gt;x")
    expect(page).not_to have_css("b")
  end

  it "shows nothing for a blank query" do
    me = create(:user)
    create(:issue, user: me, title: "Anything")
    login_as(me)

    get(open_issue_search_path(query: ""))

    expect(response).to be_successful
    expect(page).not_to have_css("a")
    expect(page).not_to have_content("No Issues match")
  end

  it "treats a non-text query as blank" do
    me = create(:user)
    create(:issue, user: me, title: "Anything")
    login_as(me)

    get(open_issue_search_path, params: {query: {a: "anything"}})

    expect(response).to be_successful
    expect(page).not_to have_css("a")
    expect(page).not_to have_content("No Issues match")
  end
end

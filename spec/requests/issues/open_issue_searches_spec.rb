require "rails_helper"

RSpec.describe Issues::OpenIssueSearchesController do
  it "redirects a signed-out visitor to sign in" do
    get(open_issue_search_path(query: "a"))

    expect(response).to redirect_to(new_session_path)
  end

  it "lists my matching Issues, open and closed, in a frame" do
    me, them = create_pair(:user)
    project = create(:issues_project, user: me, key: "LA")
    issue = create(:issue, user: me, project:, title: "Login broken")
    done = create(
      :issue, user: me, project:, title: "Login done", status: :done
    )
    create(:issue, user: them, title: "Login theirs", status: :done)
    login_as(me)

    get(open_issue_search_path(query: "login"))

    expect(response).to be_successful
    expect(page).to have_link(
      "#{issue.identifier} Login broken", href: issue_path(issue)
    )
    expect(page).to have_link(
      "#{done.identifier} Login done", href: issue_path(done)
    )
    expect(page).not_to have_content("theirs")
    expect(page).not_to have_content("No Issues match")
    expect(response.body).not_to include("<html")
  end

  it "shows the empty message with the query escaped" do
    login_as(create(:user))

    get(open_issue_search_path(query: "<b>x</b>"))

    expect(response.body).to include("match \"&lt;b&gt;x")
    expect(page).not_to have_css("b")
  end

  it "shows the empty message when no open or closed Issue matches" do
    me = create(:user)
    create(:issue, user: me, title: "Open one")
    create(:issue, user: me, title: "Done one", status: :done)
    login_as(me)

    get(open_issue_search_path(query: "zzzz"))

    expect(page).to have_content("No Issues match \"zzzz\"")
    expect(page).not_to have_css("a")
  end

  it "lists my Recent Issues for a blank or spaces-only query" do
    me, them = create_pair(:user)
    older = create(:issue, user: me, title: "Older", updated_at: 2.hours.ago)
    newer = create(:issue, user: me, title: "Newer", updated_at: 1.hour.ago)
    done = create(
      :issue, user: me, title: "Done", status: :done, updated_at: 1.minute.ago
    )
    create(:issue, user: them, status: :done, updated_at: 1.second.ago)
    login_as(me)

    bodies = [{query: ""}, {query: "   "}, {query: "\t\n"}, {}].map do |params|
      get(open_issue_search_path, params:)
      [response.status, page.all("a").map { it[:href] }, page.has_css?("h4")]
    end

    hrefs = [issue_path(done), issue_path(newer), issue_path(older)]
    expect(bodies).to eq([[200, hrefs, true]] * 4)
    expect(page).to have_css("h4", text: "Recent")
    expect(response.body).not_to include("<html")
  end

  it "lists my Recent Issues for a non-text query" do
    me = create(:user)
    issue = create(:issue, user: me, title: "Anything")
    login_as(me)

    get(open_issue_search_path, params: {query: {a: "anything"}})

    expect(response).to be_successful
    expect(page).to have_css("h4", text: "Recent")
    expect(page).to have_link(href: issue_path(issue))
    expect(page).not_to have_content("No Issues match")
  end

  it "shows a title with HTML in a recent row as text" do
    me = create(:user)
    create(:issue, user: me, title: "<b>bold</b>")
    login_as(me)

    get(open_issue_search_path(query: ""))

    expect(response.body).to include("&lt;b&gt;bold&lt;/b&gt;")
    expect(page).not_to have_css("b")
  end

  it "shows nothing when I have no Issues at all" do
    me = create(:user)
    login_as(me)

    get(open_issue_search_path(query: ""))

    expect(response).to be_successful
    expect(page).to have_css("turbo-frame#open_issue_results")
    expect(page).not_to have_css("h4")
    expect(page).not_to have_css("a")
    expect(page).not_to have_content("No Issues match")
  end

  it "lists Recent Issues when all of mine are closed" do
    me = create(:user)
    done = create(:issue, user: me, status: :done)
    gone = create(:issue, user: me, status: :cancelled)
    login_as(me)

    get(open_issue_search_path(query: ""))

    expect(page).to have_css("h4", text: "Recent")
    expect(page).to have_link(href: issue_path(done))
    expect(page).to have_link(href: issue_path(gone))
    expect(page).not_to have_content("No Issues match")
  end

  it "shows a closed row like an open one, without status" do
    me = create(:user)
    open = create(:issue, user: me, title: "Same row")
    done = create(:issue, user: me, title: "Same row", status: :done)
    login_as(me)

    get(open_issue_search_path(query: "same row"))

    rows = page.all("a").map { it.text.squish }
    classes = page.all("a").map { it[:class] }
    expect(rows).to eq(
      ["#{done.identifier} Same row", "#{open.identifier} Same row"]
    )
    expect(classes.uniq.size).to eq(1)
    expect(page).not_to have_content("Done")
    expect(page).not_to have_css("svg")
  end

  it "shows no heading above search results" do
    me = create(:user)
    create(:issue, user: me, title: "Anything")
    login_as(me)

    get(open_issue_search_path(query: "anything"))

    expect(page).to have_link(text: "Anything")
    expect(page).not_to have_css("h4")
  end
end

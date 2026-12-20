require "rails_helper"

RSpec.describe Issues::ParentSearchesController do
  def results
    page.all("turbo-frame#issue_parent_search_results button").map do
      it.text.squish.delete_suffix(" Set as parent")
    end
  end

  it "redirects a signed-out visitor to sign in" do
    issue = create(:issue)

    get(issue_parent_search_path(issue, query: "abc"))

    expect(response).to redirect_to(new_session_path)
  end

  it "lists open issues of the same project that match, in a frame" do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    current = create(:issue, user:, project:, title: "Login current")
    other = create(:issue, user:, project:, title: "Login other")
    login_as(user)

    get(issue_parent_search_path(current, query: "login"))

    expect(response).to be_successful
    expect(response.body).not_to include("<html")
    expect(results).to eq(["#{other.identifier} Login other"])
  end

  it "matches on the identifier as well as the title" do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    current = create(:issue, user:, project:, title: "Current")
    other = create(:issue, user:, project:, title: "Other")
    login_as(user)

    get(issue_parent_search_path(current, query: other.identifier))

    expect(results).to eq(["#{other.identifier} Other"])
  end

  it "offers a Done Issue of the Project by title" do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    current = create(:issue, user:, project:, title: "Current")
    done = create(:issue, user:, project:, status: :done, title: "Match done")
    login_as(user)

    get(issue_parent_search_path(current, query: "match"))

    expect(results).to eq(["#{done.identifier} Match done"])
  end

  it "offers a Cancelled Issue of the Project by identifier" do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    current = create(:issue, user:, project:, title: "Current")
    gone = create(:issue, user:, project:, status: :cancelled, title: "Gone")
    login_as(user)

    get(issue_parent_search_path(current, query: gone.identifier))

    expect(results).to eq(["#{gone.identifier} Gone"])
  end

  it "never offers the Issue itself when it is closed" do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    current = create(
      :issue, user:, project:, title: "Match current", status: :done
    )
    open = create(:issue, user:, project:, title: "Match open")
    login_as(user)

    get(issue_parent_search_path(current, query: "match"))

    expect(results).to eq(["#{open.identifier} Match open"])
  end

  it "never offers foreign, other-project or descendant issues" do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    current = create(:issue, user:, project:, title: "Match current")
    child = create(
      :issue, user:, project:, parent: current, title: "Match c",
      status: :done
    )
    create(
      :issue, user:, project:, parent: child, title: "Match grandchild",
      status: :cancelled
    )
    create(:issue, user:, status: :done, title: "Match elsewhere")
    create(:issue, status: :done, title: "Match theirs")
    open = create(:issue, user:, project:, title: "Match open")
    login_as(user)

    get(issue_parent_search_path(current, query: "match"))

    expect(results).to eq(["#{open.identifier} Match open"])
  end

  it "lists nothing for an empty query" do
    user = create(:user)
    current = create(:issue, user:)
    login_as(user)

    get(issue_parent_search_path(current, query: ""))

    expect(response).to be_successful
    expect(results).to eq([])
    expect(page).not_to have_content("No Issues match")
  end

  it "lists nothing when the query parameter is missing" do
    user = create(:user)
    current = create(:issue, user:)
    create(:issue, user:, project: current.project, title: "Other")
    login_as(user)

    get(issue_parent_search_path(current))

    expect(response).to be_successful
    expect(page).to have_css("turbo-frame#issue_parent_search_results")
    expect(results).to eq([])
    expect(page).not_to have_content("No Issues match")
  end

  it "answers a query sent as an array without a server error" do
    user = create(:user)
    current = create(:issue, user:)
    create(:issue, user:, project: current.project, title: "Other")
    login_as(user)

    get(issue_parent_search_path(current), params: {query: ["Other"]})

    expect(response).to be_successful
  end

  it "says so when nothing matches" do
    user = create(:user)
    current = create(:issue, user:)
    login_as(user)

    get(issue_parent_search_path(current, query: "zzzzz"))

    expect(page).to have_content('No Issues match "zzzzz"')
  end

  it "answers 404 for another user's issue" do
    user = create(:user)
    theirs = create(:issue)
    login_as(user)

    get(issue_parent_search_path(theirs, query: "issue"))

    expect(response).to have_http_status(:not_found)
  end
end

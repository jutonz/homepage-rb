require "rails_helper"

RSpec.describe Issues::LinkSearchesController do
  def results
    page.all("turbo-frame#issue_link_search_results button").map do
      it.text.squish
    end
  end

  it "redirects a signed-out visitor to sign in" do
    issue = create(:issue)

    get(issue_link_search_path(issue, query: "abc"))

    expect(response).to redirect_to(new_session_path)
  end

  it "lists my other matching issues in a frame, never the current one" do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    current = create(:issue, user:, project:, title: "Login current")
    other = create(:issue, user:, project:, title: "Login other")
    create(:issue, title: "Login theirs")
    login_as(user)

    get(issue_link_search_path(current, query: "login", type: "blocks"))

    expect(response).to be_successful
    expect(response.body).not_to include("<html")
    expect(results.size).to eq(1)
    expect(results.first).to start_with("#{other.identifier} Login other")
  end

  it "renders palette results with a status pill, closed ones included" do
    user = create(:user)
    current = create(:issue, user:, title: "Current")
    done = create(:issue, user:, title: "Shipped", status: :done)
    cancelled = create(:issue, user:, title: "Shipped too", status: :cancelled)
    login_as(user)

    get(issue_link_search_path(current, query: "shipped", type: "blocks"))

    expect(results).to contain_exactly(
      "#{done.identifier} Shipped Done",
      "#{cancelled.identifier} Shipped too Cancelled"
    )
  end

  it "leaves out Issues linked by the chosen type, keeps other types" do
    user = create(:user)
    current = create(:issue, user:, title: "Current")
    blocked = create(:issue, user:, title: "Match blocked")
    create(:issues_link, source_issue: current, target_issue: blocked)
    login_as(user)

    get(issue_link_search_path(current, query: "match", type: "blocks"))
    as_blocks = results
    get(issue_link_search_path(current, query: "match", type: "related"))
    as_related = results

    expect(as_blocks).to eq([])
    expect(as_related.size).to eq(1)
  end

  it "lists matches for a missing or unknown type and posts it unchanged" do
    user = create(:user)
    current = create(:issue, user:, title: "Current")
    other = create(:issue, user:, title: "Match other")
    create(:issues_link, source_issue: current, target_issue: other)
    login_as(user)

    get(issue_link_search_path(current, query: "match"))
    missing = page.all("input[name='link[type]']", visible: :all)
      .map { it[:value] }
    get(issue_link_search_path(current, query: "match", type: "bogus"))
    bogus = page.all("input[name='link[type]']", visible: :all)
      .map { it[:value] }

    expect(missing).to eq([""])
    expect(bogus).to eq(["bogus"])
    expect(results.size).to eq(1)
  end

  it "puts an exact identifier match first" do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    others = create_list(:issue, 10, user:, project:, title: "Match")
    current = create(:issue, user:, project:, title: "Current")
    login_as(user)

    get(issue_link_search_path(current, query: "web-1"))

    expect(results.first).to start_with("WEB-1 ")
    expect(results.size).to eq(2)
    expect(results.last).to start_with(others.last.identifier)
  end

  it "lists at most eight issues" do
    user = create(:user)
    project = create(:issues_project, :web, user:)
    create_list(:issue, 10, user:, project:, title: "Match")
    current = create(:issue, user:, project:, title: "Current")
    login_as(user)

    get(issue_link_search_path(current, query: "match"))

    expect(results.size).to eq(8)
  end

  it "sends the chosen type and the issue with each result" do
    user = create(:user)
    current, other = create_pair(:issue, user:)
    login_as(user)

    get(issue_link_search_path(current, query: other.title, type: "blocked_by"))

    form = page.find("turbo-frame#issue_link_search_results form")
    expect(form[:action]).to eq(issue_links_path(current))
    expect(page).to have_css(
      "input[name='link[type]'][value='blocked_by']", visible: :all
    )
    expect(page).to have_css(
      "input[name='link[issue_id]'][value='#{other.id}']", visible: :all
    )
  end

  it "lists nothing for an empty query" do
    user = create(:user)
    current, = create_pair(:issue, user:)
    login_as(user)

    get(issue_link_search_path(current, query: ""))

    expect(response).to be_successful
    expect(results).to eq([])
    expect(page).not_to have_content("No Issues match")
  end

  it "says so when nothing matches" do
    user = create(:user)
    current, = create_pair(:issue, user:)
    login_as(user)

    get(issue_link_search_path(current, query: "zzzzz"))

    expect(page).to have_content('No Issues match "zzzzz"')
  end

  it "answers 404 for another user's issue" do
    user = create(:user)
    theirs = create(:issue)
    create(:issue, user:, title: "Mine")
    login_as(user)

    get(issue_link_search_path(theirs, query: "mine"))

    expect(response).to have_http_status(:not_found)
  end
end

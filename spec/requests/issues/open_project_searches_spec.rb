require "rails_helper"

RSpec.describe Issues::OpenProjectSearchesController do
  it "redirects a signed-out visitor to sign in without a query" do
    create(:issues_project, key: "SECRET")

    get(open_project_search_path)

    expect(response).to redirect_to(new_session_path)
    expect(response.body).not_to include("SECRET")
  end

  it "redirects a signed-out visitor to sign in with a query" do
    create(:issues_project, key: "SECRET")

    get(open_project_search_path(query: "secret"))

    expect(response).to redirect_to(new_session_path)
    expect(response.body).not_to include("SECRET")
  end

  it "lists my Projects in a frame with a link to each Board" do
    me, them = create_pair(:user)
    beta = create(:issues_project, user: me, key: "Beta", name: "Second")
    alpha = create(:issues_project, user: me, key: "alpha", name: "First")
    create(:issues_project, user: them, key: "THEIRS", name: "Theirs")
    login_as(me)

    get(open_project_search_path)

    expect(response).to be_successful
    expect(page.all("a").map { it[:href] }).to eq(
      [project_path(alpha), project_path(beta)]
    )
    expect(page).to have_css("turbo-frame#open_project_results")
    expect(page).not_to have_content("THEIRS")
    expect(response.body).not_to include("<html")
  end

  it "filters my Projects by the query and hides another user's" do
    me, them = create_pair(:user)
    mine = create(:issues_project, user: me, key: "WEB", name: "Homepage")
    create(:issues_project, user: me, key: "OPS", name: "Infra")
    create(:issues_project, user: them, key: "WEBX", name: "Web theirs")
    login_as(me)

    get(open_project_search_path(query: "web"))

    expect(page.all("a").map { it[:href] }).to eq([project_path(mine)])
    expect(page).not_to have_content("WEBX")
    expect(page).not_to have_content("OPS")
  end

  it "shows No matching projects for a query that matches nothing" do
    me = create(:user)
    create(:issues_project, user: me, key: "WEB")
    login_as(me)

    get(open_project_search_path(query: "zzz"))

    expect(page).to have_css("p", text: "No matching projects")
    expect(page).not_to have_css("a")
  end

  it "shows No projects yet and a New Project link with no Projects" do
    login_as(create(:user))

    get(open_project_search_path)

    expect(page).to have_content("No projects yet")
    expect(page).to have_link("New Project", href: new_project_path)
  end

  it "lists every Project for a non-text query" do
    me = create(:user)
    project = create(:issues_project, user: me)
    login_as(me)

    get(open_project_search_path, params: {query: {a: "x"}})

    expect(response).to be_successful
    expect(page).to have_link(href: project_path(project))
  end

  it "shows a key and name with HTML characters as text" do
    me = create(:user)
    create(:issues_project, user: me, key: "<b>&", name: "<i>&</i>")
    login_as(me)

    get(open_project_search_path)

    expect(response.body).to include("&lt;b&gt;&amp;")
    expect(response.body).to include("&lt;i&gt;&amp;&lt;/i&gt;")
    expect(page).not_to have_css("b")
    expect(page).not_to have_css("i")
  end
end

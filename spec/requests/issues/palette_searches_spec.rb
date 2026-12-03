require "rails_helper"

RSpec.describe Issues::PaletteSearchesController do
  it "redirects a signed-out visitor to sign in" do
    get(palette_search_path(query: "a"))

    expect(response).to redirect_to(new_session_path)
  end

  it "lists my matching issues and projects in a frame" do
    me, them = create_pair(:user)
    project = create(:issues_project, user: me, name: "Login app", key: "LA")
    issue = create(:issue, user: me, project:, title: "Login broken")
    create(:issue, user: them, title: "Login theirs")
    create(:issues_project, user: them, name: "Login theirs")
    login_as(me)

    get(palette_search_path(query: "login"))

    expect(response).to be_successful
    expect(page).to have_link("LA Login app", href: project_path(project))
    expect(page).to have_link(
      "#{issue.identifier} Login broken", href: issue_path(issue)
    )
    expect(page).not_to have_content("theirs")
    expect(response.body).not_to include("<html")
  end
end

require "rails_helper"

RSpec.describe HomesController do
  describe "show" do
    it "if not logged in, redirects" do
      get(home_path)
      expect(response).to redirect_to(new_session_path)
      expect(session[:return_to]).to eql(home_path)
    end

    it "says hi if logged in" do
      user = create(:user)
      login_as(user)

      get(home_path)

      expect(response.body).to include("Signed in as #{user.email}")
    end

    it "describes shared bills in terms of payors" do
      login_as(create(:user))

      get(home_path)

      expect(page.text).to include(
        "Track and manage shared expenses with bills, payors, and payment"
      )
      expect(page.text).not_to match(/payee/i)
    end

    it "keeps the Homepage page title" do
      login_as(create(:user))

      get(home_path)

      expect(response).to have_http_status(:ok)
      expect(page.title).to eq("Homepage")
    end

    it "shows a Settings card and no API Access card" do
      user = create(:user)
      login_as(user)

      get(home_path)

      expect(page).to have_css("h3", text: "Settings")
      expect(page).to have_content(
        "Choose your Theme and manage your API tokens."
      )
      expect(page).to have_link("Manage Settings", href: settings_path)
      expect(page).not_to have_css("h3", text: "API Access")
      expect(page).to have_text("Signed in as #{user.email}")
    end

    it "shows the Settings card at root" do
      user = create(:user)
      login_as(user)

      get(root_path)

      expect(page).to have_link("Manage Settings", href: settings_path)
      expect(page).not_to have_css("h3", text: "API Access")
      expect(page).to have_text("Signed in as #{user.email}")
    end

    it "shows a Projects card" do
      user = create(:user)
      login_as(user)

      get(home_path)

      expect(page).to have_css("h3", text: "Projects")
      expect(page).to have_content(
        "Organize your work into projects and track each project's issues."
      )
      expect(page).to have_link("View Projects", href: projects_path)
      expect(page).not_to have_link(href: labels_path)
    end

    it "shows only View Projects on the Projects card at root" do
      user = create(:user)
      create(:issues_project, user:)
      create(:issues_label, user:)
      login_as(user)

      get(root_path)

      card = page.find("h3", text: "Projects").ancestor("div.bg-surface")
      expect(card).to have_link("View Projects", href: projects_path)
      expect(card).to have_link(count: 1)
      expect(page).not_to have_link("View Labels")
      expect(page).not_to have_link(href: labels_path)
    end
  end
end

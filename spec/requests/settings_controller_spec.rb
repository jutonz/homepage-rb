require "rails_helper"

RSpec.describe SettingsController do
  describe "show" do
    it "shows the Settings page with a Theme section and token link" do
      user = create(:user)
      login_as(user)

      get(settings_path)

      expect(response).to have_http_status(:ok)
      expect(page).to have_css("h1", text: "Settings")
      expect(page).to have_css("h3", text: "Theme")
      expect(page).to have_checked_field("System default")
      expect(page).to have_link(
        "Manage API tokens",
        href: settings_api_tokens_path
      )
    end

    it "renders an empty Flash stack outside main" do
      user = create(:user)
      login_as(user)

      get(settings_path)

      expect(page).to have_css(
        "body > [data-role=flash-stack] [role=status]:empty"
      )
      expect(page).to have_css(
        "body > [data-role=flash-stack] [role=alert]:empty"
      )
      expect(page).to have_no_css("main [data-role=flash-stack]")
    end

    it "links the Home breadcrumb to the home page" do
      user = create(:user)
      login_as(user)

      get(settings_path)

      expect(page).to have_link("Home", href: home_path)
    end

    it "describes the API tokens section" do
      user = create(:user)
      login_as(user)

      get(settings_path)

      expect(page).to have_text(
        "Manage your API tokens for programmatic access to your data " \
        "and integrations.",
        normalize_ws: true
      )
    end

    it "opens the API tokens list from the link" do
      user = create(:user)
      login_as(user)

      get(settings_path)
      get(page.find_link("Manage API tokens")[:href])

      expect(response).to have_http_status(:ok)
      expect(page).to have_css("h1", text: "Tokens")
    end

    it "checks the stored theme" do
      user = create(:user, theme: "dark")
      login_as(user)

      get(settings_path)

      expect(page).to have_checked_field("Dark")
      expect(page).to have_unchecked_field("Light")
    end

    it "redirects a signed-out visitor to sign in" do
      get(settings_path)

      expect(response).to redirect_to(new_session_path)
      expect(session[:return_to]).to eql(settings_path)
    end
  end
end

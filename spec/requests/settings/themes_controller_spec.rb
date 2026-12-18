require "rails_helper"

RSpec.describe Settings::ThemesController do
  describe "update" do
    it "saves dark, redirects, and shows the notice" do
      user = create(:user)
      login_as(user)

      patch(settings_theme_path, params: {user: {theme: "dark"}})

      expect(response).to redirect_to(settings_path)
      expect(user.reload.theme).to eq("dark")
      follow_redirect!
      expect(page).to have_text("Theme saved.")
      expect(page).to have_checked_field("Dark")
    end

    it "saves light" do
      user = create(:user)
      login_as(user)

      patch(settings_theme_path, params: {user: {theme: "light"}})

      expect(response).to redirect_to(settings_path)
      expect(user.reload.theme).to eq("light")
      follow_redirect!
      expect(page).to have_checked_field("Light")
    end

    it "saves system_default over a stored theme" do
      user = create(:user, theme: "dark")
      login_as(user)

      patch(settings_theme_path, params: {user: {theme: "system_default"}})

      expect(response).to redirect_to(settings_path)
      expect(user.reload.theme).to eq("system_default")
      follow_redirect!
      expect(page).to have_checked_field("System default")
    end

    it "saves the theme the user already has" do
      user = create(:user)
      login_as(user)

      patch(settings_theme_path, params: {user: {theme: "system_default"}})

      expect(response).to redirect_to(settings_path)
      expect(user.reload.theme).to eq("system_default")
      follow_redirect!
      expect(page).to have_text("Theme saved.")
    end

    it "changes only the signed-in user and ignores other attributes" do
      user = create(:user)
      other = create(:user, theme: "light")
      email = user.email
      login_as(user)

      patch(
        settings_theme_path,
        params: {
          user: {theme: "dark", id: other.id, email: "evil@example.com"}
        }
      )

      expect(response).to redirect_to(settings_path)
      expect(user.reload.theme).to eq("dark")
      expect(user.email).to eq(email)
      expect(other.reload.theme).to eq("light")
      expect(User.exists?(email: "evil@example.com")).to be(false)
    end

    it "redirects a signed-out request and changes no user" do
      user = create(:user)

      patch(settings_theme_path, params: {user: {theme: "dark"}})

      expect(response).to redirect_to(new_session_path)
      expect(user.reload.theme).to eq("system_default")
    end

    it "rejects an unknown theme with 422" do
      user = create(:user, theme: "light")
      login_as(user)

      patch(settings_theme_path, params: {user: {theme: "bogus"}})

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_css("h3", text: "Theme")
      expect(page).to have_css(".error", text: "is not included in the list")
      expect(user.reload.theme).to eq("light")
    end

    it "rejects a wrong-case theme with 422" do
      user = create(:user, theme: "light")
      login_as(user)

      patch(settings_theme_path, params: {user: {theme: "Dark"}})

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_css(".error", text: "is not included in the list")
      expect(user.reload.theme).to eq("light")
    end

    it "rejects an empty theme with 422" do
      user = create(:user, theme: "light")
      login_as(user)

      patch(settings_theme_path, params: {user: {theme: ""}})

      expect(response).to have_http_status(:unprocessable_content)
      expect(page).to have_css(".error", text: "is not included in the list")
      expect(user.reload.theme).to eq("light")
    end

    it "rejects a JSON null theme with 422" do
      user = create(:user, theme: "light")
      login_as(user)

      patch(
        settings_theme_path,
        params: {user: {theme: nil}}.to_json,
        headers: {"CONTENT_TYPE" => "application/json"}
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(user.reload.theme).to eq("light")
    end

    it "returns 400 with no user key" do
      user = create(:user, theme: "light")
      login_as(user)

      patch(settings_theme_path, params: {other: "x"})

      expect(response).to have_http_status(:bad_request)
      expect(user.reload.theme).to eq("light")
    end

    it "returns 400 with a user but no theme key" do
      user = create(:user, theme: "light")
      login_as(user)

      patch(settings_theme_path, params: {user: {other: "x"}})

      expect(response).to have_http_status(:bad_request)
      expect(user.reload.theme).to eq("light")
    end

    it "returns 400 with an array theme" do
      user = create(:user, theme: "light")
      login_as(user)

      patch(settings_theme_path, params: {user: {theme: ["dark"]}})

      expect(response).to have_http_status(:bad_request)
      expect(user.reload.theme).to eq("light")
    end
  end
end

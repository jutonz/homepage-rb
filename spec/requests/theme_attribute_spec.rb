require "rails_helper"

RSpec.describe "Theme attribute on the body", type: :request do
  it "names dark for a Dark user" do
    login_as(create(:user, theme: "dark"))

    get(settings_path)

    expect(response).to be_successful
    expect(page).to have_css("body[data-theme='dark']")
  end

  it "names light for a Light user" do
    login_as(create(:user, theme: "light"))

    get(settings_path)

    expect(response).to be_successful
    expect(page).to have_css("body[data-theme='light']")
  end

  it "names system_default for a System default user" do
    login_as(create(:user, theme: "system_default"))

    get(settings_path)

    expect(response).to be_successful
    expect(page).to have_css("body[data-theme='system_default']")
  end

  it "names system_default for a signed-out visitor" do
    invitation = create(:user_group_invitation)

    get(invitation_path(invitation.token))

    expect(response).to be_successful
    expect(page).to have_css("body[data-theme='system_default']")
  end

  it "puts no theme attribute on html and sets none from a script" do
    login_as(create(:user, theme: "dark"))

    get(settings_path)

    expect(page).to have_css("body[data-theme='dark']")
    expect(page).to have_css("html")
    expect(page).to have_no_css("html[data-theme]")
    expect(page).to have_no_css("html[class]")
    scripts = page.all("script", visible: :all)
    expect(scripts).not_to be_empty
    expect(scripts.map { it.text(:all) }.join).not_to match(/theme/i)
  end

  it "shows the saved Theme after a rejected save of a Light user" do
    login_as(create(:user, theme: "light"))

    patch(settings_theme_path, params: {user: {theme: "bogus"}})

    expect(response).to have_http_status(:unprocessable_content)
    expect(page).to have_css(".error", text: "is not included in the list")
    expect(page).to have_css("body[data-theme='light']")
  end

  it "shows the saved Theme after a rejected save of a Dark user" do
    login_as(create(:user, theme: "dark"))

    patch(settings_theme_path, params: {user: {theme: "bogus"}})

    expect(response).to have_http_status(:unprocessable_content)
    expect(page).to have_css(".error", text: "is not included in the list")
    expect(page).to have_css("body[data-theme='dark']")
  end
end

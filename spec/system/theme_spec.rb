require "rails_helper"

RSpec.describe "Theme", type: :system do
  it "shows a Dark user dark colours in both OS settings and layouts", :js do
    user = create(:user, theme: "dark")
    project = create(:issues_project, user:)
    login_as(user)

    visit(home_path)
    os_color_scheme("light")

    expect_dark_page
    expect(color_schemes).to eq(%w[dark dark])

    os_color_scheme("dark")

    expect_dark_page
    expect(color_schemes).to eq(%w[dark dark])

    visit(project_path(project))

    expect(page).to have_css("[data-role=board-column]", count: 6)
    expect_dark_page
    expect(page).to have_css("body[data-theme='dark']")
  end

  it "shows a Light user light colours in both OS settings", :js do
    user = create(:user, theme: "light")
    login_as(user)

    visit(home_path)
    os_color_scheme("dark")

    expect(page).to have_css("body[data-theme='light']")
    expect_light_page
    expect(color_schemes).to eq(%w[normal normal])

    os_color_scheme("light")

    expect_light_page
    expect(color_schemes).to eq(%w[normal normal])
  end

  it "makes System default follow the OS setting without a reload", :js do
    user = create(:user, theme: "system_default")
    login_as(user)

    visit(home_path)
    page.execute_script("window.theme_marker = 1")
    os_color_scheme("dark")

    expect_dark_page
    expect(color_schemes).to eq(%w[dark dark])

    os_color_scheme("light")

    expect_light_page
    expect(color_schemes).to eq(%w[normal normal])

    os_color_scheme("dark")

    expect_dark_page
    expect(page.evaluate_script("window.theme_marker")).to eq(1)
  end

  it "makes a signed-out visitor's invitation page follow the OS", :js do
    invitation = create(:user_group_invitation)

    visit(invitation_path(invitation.token))
    os_color_scheme("dark")

    expect(page).to have_css("body[data-theme='system_default']")
    expect_dark_page

    os_color_scheme("light")

    expect_light_page
  end

  it "shows the saved Theme's colours after each save", :js do
    user = create(:user, theme: "light")
    login_as(user)

    visit(settings_path)
    os_color_scheme("light")
    expect_light_page

    choose("Dark")
    click_button("Save theme")

    expect(page).to have_content("Theme saved.")
    expect_dark_page

    choose("Light")
    click_button("Save theme")

    expect(page).to have_css("body[data-theme='light']")
    expect_light_page

    choose("Dark")
    click_button("Save theme")

    expect(page).to have_css("body[data-theme='dark']")
    choose("System default")
    click_button("Save theme")

    expect(page).to have_css("body[data-theme='system_default']")
    expect_light_page
  end

  it "carries a saved Theme through a Turbo visit and a morph refresh", :js do
    user = create(:user, theme: "light")
    login_as(user)

    visit(settings_path)
    choose("Dark")
    click_button("Save theme")
    expect(page).to have_content("Theme saved.")
    expect_dark_page

    click_link("Home")

    expect(page).to have_current_path(home_path)
    expect_dark_page

    user.reload.update!(theme: "light")
    page.execute_script(
      "Turbo.visit(location.href, {action: 'replace'})"
    )

    expect(page).to have_css("body[data-theme='light']")
    expect_light_page
  end

  it "gives a Dark user slate-100 body text", :js do
    user = create(:user, theme: "dark")
    login_as(user)

    visit(home_path)

    body_color = page.evaluate_script(
      "getComputedStyle(document.body).color"
    )
    expect(body_color).to eq(resolved_color("var(--color-slate-100)"))
  end

  it "keeps text readable on every surface in both Themes", :js do
    foregrounds = %w[fg fg-muted]
    backgrounds = %w[canvas surface surface-muted]

    %w[light dark].each do |theme|
      user = create(:user, theme:)
      login_as(user)

      visit(home_path)

      ratios = contrast_ratios(foregrounds, backgrounds)
      expect(ratios.size).to eq(6)
      expect(ratios.select { |_, ratio| ratio < 4.5 }).to eq({})
    end
  end
end

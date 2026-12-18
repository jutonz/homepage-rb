require "rails_helper"

RSpec.describe Settings::ThemeFormComponent, type: :component do
  it "posts to the theme path with a save button" do
    user = build_stubbed(:user)

    render_inline(described_class.new(user:))

    expect(page).to have_css("form[action='#{settings_theme_path}']")
    expect(page).to have_css(
      "input[name='_method'][value='patch']",
      visible: :all
    )
    expect(page).to have_button("Save theme")
  end

  it "shows the radios in order Light, Dark, System default" do
    user = build_stubbed(:user)

    render_inline(described_class.new(user:))

    labels = page.all("span.radio label").map(&:text)
    expect(labels).to eq(["Light", "Dark", "System default"])
  end

  it "has no label above the radios besides the card title" do
    user = build_stubbed(:user)

    render_inline(described_class.new(user:))

    expect(page).to have_css("span.radio label", count: 3)
    expect(page).to have_no_css("label.radio_buttons")
  end

  it "checks only the stored Light theme" do
    user = build_stubbed(:user, theme: "light")

    render_inline(described_class.new(user:))

    expect(page).to have_checked_field("Light")
    expect(page).to have_unchecked_field("Dark")
    expect(page).to have_unchecked_field("System default")
  end

  it "checks only the stored Dark theme" do
    user = build_stubbed(:user, theme: "dark")

    render_inline(described_class.new(user:))

    expect(page).to have_checked_field("Dark")
    expect(page).to have_unchecked_field("Light")
    expect(page).to have_unchecked_field("System default")
  end

  it "checks only the stored System default theme" do
    user = build_stubbed(:user, theme: "system_default")

    render_inline(described_class.new(user:))

    expect(page).to have_checked_field("System default")
    expect(page).to have_unchecked_field("Light")
    expect(page).to have_unchecked_field("Dark")
  end
end

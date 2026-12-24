require "rails_helper"

RSpec.describe "Label colors", type: :system do
  it "moves through the Color group by keyboard", :js do
    login_as(create(:user))
    visit(new_label_path)

    find_field("Name").send_keys(:tab)
    expect(page).to have_css("input[value=gray]:focus:checked")
    find("input[value=gray]").send_keys(:down)
    expect(page).to have_css("input[value=red]:focus:checked")

    group = playwright.get_by_role("radiogroup", name: "Color", exact: true)
    expect(group.count).to eq(1)
    expect(group.get_by_role("radio", name: /^Red/).checked?).to be(true)
  end

  it "keeps every Label color readable in each Theme", :js do
    pills = "[role=radiogroup] label[for] span.rounded-full"

    [%w[light light], %w[dark light], %w[system_default dark]]
      .each do |theme, scheme|
        login_as(create(:user, theme:))
        visit(new_label_path)
        os_color_scheme(scheme)

        ratios = element_contrast_ratios(pills)
        expect(ratios.size).to eq(18)
        expect(ratios.select { |_, ratio| ratio < 4.5 }).to eq({})
      end
  end
end

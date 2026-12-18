require "rails_helper"

RSpec.describe "Label colors", type: :system do
  it "moves through the Color group by keyboard", :js do
    login_as(create(:user))
    visit(new_label_path)

    find_field("Name").send_keys(:tab)
    expect(page).to have_css("input[value=gray]:focus:checked")
    find("input[value=gray]").send_keys(:down)
    expect(page).to have_css("input[value=blue]:focus:checked")

    group = playwright.get_by_role("radiogroup", name: "Color", exact: true)
    expect(group.count).to eq(1)
    expect(group.get_by_role("radio", name: /^Blue/).checked?).to be(true)
  end
end

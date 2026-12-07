require "rails_helper"

RSpec.describe Issues::LabelFormComponent, type: :component do
  it "renders the name field and a create button" do
    label = build(:issues_label, user: nil)

    render_inline(described_class.new(label:))

    expect(page).to have_css("form[action='#{labels_path}']")
    expect(page).to have_css("input#label_name[autofocus]")
    expect(page).to have_field("Name")
    expect(page).to have_button("Create Label")
  end

  it "fills the name from the label and posts to it" do
    label = build_stubbed(:issues_label, name: "Bug")

    render_inline(described_class.new(label:))

    expect(page).to have_css("form[action='#{label_path(label)}']")
    expect(page).to have_field("Name", with: "Bug")
    expect(page).to have_button("Update Label")
  end

  it "shows validation errors" do
    label = build(:issues_label, user: nil, name: "")
    label.validate

    render_inline(described_class.new(label:))

    expect(page).to have_content("can't be blank")
  end
end

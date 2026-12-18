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

  it "offers the six colors in order with Gray checked on a new label" do
    label = build(:issues_label, user: nil)

    render_inline(described_class.new(label:))

    radios = page.all("input[type=radio][name='label[color]']")
    expect(radios.map { it[:value] })
      .to eq(%w[gray blue green red purple teal])
    expect(radios.select { it.checked? }.map { it[:value] }).to eq(["gray"])
    expect(radios.map { it[:required] }.uniq).to eq(["required"])
    expect(page).to have_css("label.required", text: /Color/)
  end

  it "checks the saved color of an existing label" do
    label = build_stubbed(:issues_label, color: "teal")

    render_inline(described_class.new(label:))

    checked = page.all("input[type=radio]").select { it.checked? }
    expect(checked.map { it[:value] }).to eq(["teal"])
  end

  it "names the group Color and each option by its color" do
    label = build(:issues_label, user: nil)

    render_inline(described_class.new(label:))

    expect(page).to have_css("[role=radiogroup][aria-label='Color']")
    expect(page.all("[role=radiogroup] label[for]").map { it.text.split.first })
      .to eq(%w[Gray Blue Green Red Purple Teal])
  end

  it "sends a blank color when no option is chosen" do
    label = build(:issues_label, user: nil)

    render_inline(described_class.new(label:))

    fields = page.all("input[name='label[color]']", visible: :all)
    expect(fields.first[:type]).to eq("hidden")
    expect(fields.first[:value]).to eq("")
  end

  it "shows the current name in each option pill" do
    label = build_stubbed(:issues_label, name: "Bug")

    render_inline(described_class.new(label:))

    pills = page.all("[role=radiogroup] label[for] span.rounded-full")
    expect(pills.map { it.text.squish }).to eq(["Bug"] * 6)
  end

  it "shows Label in each option pill when the name is blank" do
    label = build(:issues_label, user: nil, name: "")

    render_inline(described_class.new(label:))

    pills = page.all("[role=radiogroup] label[for] span.rounded-full")
    expect(pills.map { it.text.squish }).to eq(["Label"] * 6)
  end

  it "escapes the name in the option pills" do
    label = build_stubbed(:issues_label, name: "<b>&")

    render_inline(described_class.new(label:))

    pills = page.all("[role=radiogroup] label[for] span.rounded-full")
    expect(pills.map { it.text.squish }).to eq(["<b>&"] * 6)
    expect(page).to have_no_css("[role=radiogroup] b")
  end

  it "checks no option and shows the error for an invalid color" do
    label = build(:issues_label, user: nil, color: "pink")
    label.validate

    render_inline(described_class.new(label:))

    expect(page.all("input[type=radio]").select { it.checked? }).to be_empty
    expect(page).to have_css(
      "[role=radiogroup] span.error",
      text: "Choose a valid color."
    )
  end

  it "keeps the submitted color when only the name is wrong" do
    label = build(:issues_label, user: nil, name: "", color: "red")
    label.validate

    render_inline(described_class.new(label:))

    checked = page.all("input[type=radio]").select { it.checked? }
    expect(checked.map { it[:value] }).to eq(["red"])
    expect(page).to have_content("can't be blank")
  end
end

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

  it "offers the eighteen colors in order with Gray checked on a new label" do
    label = build(:issues_label, user: nil)

    render_inline(described_class.new(label:))

    radios = page.all("input[type=radio][name='label[color]']")
    expect(radios.map { it[:value] }).to eq(
      %w[
        gray red orange amber yellow lime green emerald teal cyan sky blue
        indigo violet purple fuchsia pink rose
      ]
    )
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
      .to eq(%w[
        Gray Red Orange Amber Yellow Lime Green Emerald Teal Cyan Sky Blue
        Indigo Violet Purple Fuchsia Pink Rose
      ])
  end

  it "sends a blank color when no option is chosen" do
    label = build(:issues_label, user: nil)

    render_inline(described_class.new(label:))

    fields = page.all("input[name='label[color]']", visible: :all)
    expect(fields.first[:type]).to eq("hidden")
    expect(fields.first[:value]).to eq("")
  end

  it "lays the options out as a responsive grid" do
    label = build(:issues_label, user: nil)

    render_inline(described_class.new(label:))

    wrapper = page.find("[role=radiogroup] .grid")
    expect(wrapper[:class].split).to include(
      "grid-cols-2", "sm:grid-cols-3", "md:grid-cols-4"
    )
  end

  it "reads each color name once, in a pill of that color" do
    label = build_stubbed(:issues_label, name: "Bug")

    render_inline(described_class.new(label:))

    options = page.all("[role=radiogroup] label[for]")
    colors = Issues::Label.colors.keys
    expect(options.map { it.text.squish }).to eq(colors.map(&:humanize))
    expect(options.map { it.find("span.rounded-full").text.squish })
      .to eq(colors.map(&:humanize))
    pill_classes = options.map { it.find("span.rounded-full")[:class].split }
    expected = colors.map do
      PillComponent::COLOR_CLASSES.fetch(it.to_sym).split
    end
    expect(pill_classes.zip(expected).map { |got, want| want - got })
      .to all(be_empty)
    expect(page).to have_no_content("Bug")
  end

  it "shows no Label placeholder when the name is blank" do
    label = build(:issues_label, user: nil, name: "")

    render_inline(described_class.new(label:))

    expect(page.all("[role=radiogroup] label[for]")).not_to be_empty
    expect(page.find("[role=radiogroup]").text).not_to include("Label")
  end

  it "checks no option and shows the error for an invalid color" do
    label = build(:issues_label, user: nil, color: "slate")
    label.validate

    render_inline(described_class.new(label:))

    expect(page.all("input[type=radio]").select { it.checked? }).to be_empty
    expect(page).to have_css(
      "[role=radiogroup] span.error",
      text: "Choose a valid color."
    )
  end
end

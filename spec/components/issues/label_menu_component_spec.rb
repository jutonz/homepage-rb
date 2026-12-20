require "rails_helper"

RSpec.describe Issues::LabelMenuComponent, type: :component do
  def menu
    page.find("[popover][data-controller='label-menu']", visible: :all)
  end

  def rows
    menu.all("[data-label-menu-target=option]", visible: :all)
  end

  it "names the trigger and points it at the menu" do
    issue = create(:issue)

    render_inline(described_class.new(issue:, attached: []))

    trigger = page.find("button[aria-label='Change labels']")
    expect(trigger[:type]).to eq("button")
    expect(trigger[:popovertarget]).to eq(menu[:id])
    expect(menu[:id]).to eq("issue_#{issue.id}_label_menu")
    expect(trigger[:title]).to eq("Change labels")
    expect(trigger[:class].split).to include(
      "size-5", "text-fg-subtle", "focus-visible:ring-2",
      "focus-visible:ring-sky-500"
    )
    expect(trigger.text).to be_blank
    expect(trigger).to have_css("svg.size-3\\.5[aria-hidden='true']")
    expect(menu).to have_field(
      "Filter labels", type: "text", visible: :all
    )
    expect(menu.find_field("Filter labels", visible: :all)[:placeholder])
      .to eq("Change labels…")
  end

  it "marks the menu as one that moves with the Ctrl keys" do
    issue = create(:issue)

    render_inline(described_class.new(issue:, attached: []))

    expect(menu["data-ctrl-navigation"]).to eq("")
  end

  it "gives the trigger the id that trigger_id names" do
    issue = build_stubbed(:issue)

    render_inline(described_class.new(issue:, attached: []))

    trigger = page.find("button[aria-label='Change labels']")
    expect(described_class.trigger_id(issue))
      .to eq("issue_#{issue.id}_label_trigger")
    expect(trigger[:id]).to eq(described_class.trigger_id(issue))
  end

  it "lists only the owner's Labels in name order, checked when attached" do
    issue = create(:issue)
    docs = create(:issues_label, user: issue.user, name: "docs")
    bug = create(:issues_label, user: issue.user, name: "Bug")
    create(:issues_label, user: issue.user, name: "Unused")
    create(:issues_label, name: "Theirs")

    render_inline(described_class.new(issue:, attached: [docs]))

    expect(rows.map { it.text.squish }).to eq(%w[Bug docs Unused])
    checked = rows.to_h do
      [it.text.squish, it.find("input", visible: :all).checked?]
    end
    expect(checked).to eq({"Bug" => false, "docs" => true, "Unused" => false})
    expect(bug).to be_persisted
  end

  it "posts the whole set with a blank id to the Label set path" do
    issue = create(:issue)
    label = create(:issues_label, user: issue.user)

    render_inline(described_class.new(issue:, attached: []))

    form = menu.find("form", visible: :all)
    expect(form[:action]).to eq("/issues/#{issue.to_param}/label_set")
    expect(form).to have_css(
      "input[type=hidden][name='_method'][value='patch']", visible: :all
    )
    expect(form).to have_css(
      "input[type=hidden][name='label_ids[]'][value='']", visible: :all
    )
    expect(form).to have_css(
      "input[type=checkbox][name='label_ids[]'][value='#{label.id}']",
      visible: :all
    )
  end

  it "truncates a long name inside its row" do
    issue = create(:issue)
    create(:issues_label, user: issue.user, name: "x" * 50)

    render_inline(described_class.new(issue:, attached: []))

    expect(rows.first.find("span", visible: :all)[:class].split)
      .to include("truncate", "min-w-0")
  end

  it "shows No Labels yet and a Create a Label link with no Labels" do
    issue = create(:issue)

    render_inline(described_class.new(issue:, attached: []))

    expect(menu.text(:all)).to include("No Labels yet.")
    expect(menu.find_link("Create a Label", visible: :all)[:href])
      .to eq("/labels/new")
    expect(rows).to be_empty
    expect(menu.find("[data-label-menu-target=empty]", visible: :all)[:hidden])
      .not_to be_nil
  end

  it "shows no Create a Label link when Labels exist" do
    issue = create(:issue)
    create(:issues_label, user: issue.user)

    render_inline(described_class.new(issue:, attached: []))

    expect(rows.size).to eq(1)
    expect(menu.text(:all)).not_to include("No Labels yet.")
    expect(menu).to have_no_link("Create a Label", visible: :all)
  end
end

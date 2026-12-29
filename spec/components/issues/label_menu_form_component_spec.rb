require "rails_helper"

RSpec.describe Issues::LabelMenuFormComponent, type: :component do
  def form = page.find("form", visible: :all)

  it "posts to the Label set of the Issue under a stable id" do
    issue = create(:issue)

    render_inline(described_class.new(issue:, attached: []))

    expect(form[:id]).to eq(described_class.form_id(issue))
    expect(form[:action]).to eq("/issues/#{issue.identifier}/label_set")
    expect(form["data-label-menu-target"]).to eq("form")
  end

  it "checks the attached Labels only" do
    issue = create(:issue)
    docs = create(:issues_label, user: issue.user, name: "Docs")
    create(:issues_label, user: issue.user, name: "Bug")

    render_inline(described_class.new(issue:, attached: [docs]))

    expect(form).to have_checked_field("Docs", visible: :all)
    expect(form).to have_unchecked_field("Bug", visible: :all)
  end

  it "points to Label creation when the user has no Labels" do
    issue = create(:issue)

    render_inline(described_class.new(issue:, attached: []))

    expect(form).to have_css("p", text: "No Labels yet.", visible: :all)
    expect(form).to have_link("Create a Label", visible: :all)
  end
end

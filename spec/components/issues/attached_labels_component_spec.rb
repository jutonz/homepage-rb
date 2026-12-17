require "rails_helper"

RSpec.describe Issues::AttachedLabelsComponent, type: :component do
  it "renders the pills inside the replaceable region" do
    labels = [
      build_stubbed(:issues_label, name: "Bug"),
      build_stubbed(:issues_label, name: "UI")
    ]

    render_inline(described_class.new(labels:))

    expect(page).to have_css("div#issue_labels.contents")
    expect(page.all("#issue_labels li").map { it.text.squish })
      .to eq(%w[Bug UI])
    expect(page).to have_no_text("None")
  end

  it "renders None in the region when there are no labels" do
    render_inline(described_class.new(labels: []))

    expect(page).to have_css("div#issue_labels", text: "None")
    expect(page).to have_no_css("ul")
  end
end

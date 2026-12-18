require "rails_helper"

RSpec.describe Issues::HeaderTitleComponent, type: :component do
  it "wraps the identifier and title in an element with its id" do
    project = build_stubbed(:issues_project, key: "P1")
    issue = build_stubbed(:issue, project:, number: 4, title: "Fix it")

    render_inline(described_class.new(issue:))

    span = page.find("span")
    expect(span[:id]).to eq("header_title_issue_#{issue.id}")
    expect(span[:id]).to eq(described_class.target_id(issue))
    expect(span.text).to eq("P1-4 Fix it")
  end

  it "returns the identifier and title with one space and no colon" do
    project = build_stubbed(:issues_project, key: "P1")
    issue = build_stubbed(:issue, project:, number: 4, title: "Fix it")

    expect(described_class.text(issue)).to eq("P1-4 Fix it")
  end

  it "renders the same text that text returns" do
    issue = build_stubbed(:issue, title: "<b>&")

    render_inline(described_class.new(issue:))

    expect(page.find("span").text).to eq(described_class.text(issue))
  end

  it "shows a title with HTML characters as literal text" do
    issue = build_stubbed(:issue, title: "<b>&")

    render_inline(described_class.new(issue:))

    expect(page.find("span").text).to end_with(" <b>&")
    expect(page).not_to have_css("b")
  end

  it "sits inside the h1 of the header and escapes the title there" do
    issue = create(:issue, title: "<b>&")
    title = ApplicationController.render(
      described_class.new(issue:), layout: false
    )

    html = ApplicationController.render(
      HeaderComponent.new(title:), layout: false
    )

    h1 = Capybara.string(html).find("h1")
    expect(h1.text.squish).to eq("#{issue.identifier} <b>&")
    expect(h1).to have_css("span#header_title_issue_#{issue.id}")
    expect(h1).not_to have_css("b")
  end

  it "leaves a String title of the header escaped" do
    html = ApplicationController.render(
      HeaderComponent.new(title: "Board <b>"), layout: false
    )

    h1 = Capybara.string(html).find("h1")
    expect(h1.text.squish).to eq("Board <b>")
    expect(h1).not_to have_css("span, b")
  end
end

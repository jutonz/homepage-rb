require "rails_helper"

RSpec.describe Issues::LinkRowsComponent, type: :component do
  def render_with(results)
    issue = build_stubbed(:issue)
    allow(Issues::LinksQuery).to receive(:call).with(issue:)
      .and_return(results)
    render_inline(described_class.new(issue:))
    issue
  end

  it "wraps the rows in an element with a per-Issue id" do
    issue = render_with([])

    expect(page).to have_css("div#link_rows_issue_#{issue.id}")
    expect(described_class.target_id(issue)).to eq(
      "link_rows_issue_#{issue.id}"
    )
  end

  it "shows each group with rows under its heading, in a fixed order" do
    render_with([
      build_stubbed(
        :issues_link_result,
        :duplicated_by,
        other_issue: build_stubbed(:issue, title: "D", number: 1)
      ),
      build_stubbed(
        :issues_link_result,
        :related,
        other_issue: build_stubbed(:issue, title: "R", number: 2)
      ),
      build_stubbed(
        :issues_link_result,
        other_issue: build_stubbed(:issue, title: "B", number: 3)
      )
    ])

    headings = page.all("h3").map { it.text.squish }
    expect(headings).to eq(["Blocks", "Related", "Duplicated by"])
    expect(page.all("ul").size).to eq(3)
    expect(page).to have_css("li", count: 3)
  end

  it "renders an empty element for an Issue with no links" do
    issue = render_with([])

    expect(page).to have_css("div#link_rows_issue_#{issue.id}")
    expect(page).not_to have_css("h3")
    expect(page).not_to have_css("li")
  end

  it "renders each row with the Issue status of the other Issue" do
    render_with([
      build_stubbed(
        :issues_link_result,
        :related,
        other_issue: build_stubbed(:issue, status: :done)
      )
    ])

    expect(page).to have_css("li", text: "Done")
  end

  it "reads the stored links when rendered outside a request" do
    link = create(:issues_link, :related)
    issue = link.source_issue

    html = ApplicationController.render(
      described_class.new(issue:), layout: false
    )

    row = Capybara.string(html).find("li")
    expect(row[:id]).to eq("issue_#{issue.id}_link_#{link.id}")
  end
end

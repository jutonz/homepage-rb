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

  it "shows all five bands in order with two rows in one band" do
    render_with(
      [
        [:duplicated_by, "D"], [:duplicate_of, "O"], [:related, "R"],
        [:blocked_by, "Y"], [nil, "First"], [nil, "Second"]
      ].each_with_index.map do |(trait, title), number|
        build_stubbed(
          :issues_link_result,
          *trait,
          other_issue: build_stubbed(:issue, title:, number: number + 1)
        )
      end
    )

    headings = page.all("h3").map { it.text.squish }
    expect(headings).to eq(
      ["Blocks", "Blocked by", "Related", "Duplicate of", "Duplicated by"]
    )
    rows = page.first("ul").all("li").map { it.text.squish }
    expect(rows.size).to eq(2)
    expect(rows.first).to include("First")
    expect(rows.last).to include("Second")
  end

  it "renders a muted No links line for an Issue with no links" do
    issue = render_with([])

    expect(page).to have_css(
      "div#link_rows_issue_#{issue.id} > p.text-fg-muted", text: "No links"
    )
    expect(page).not_to have_css("h3")
    expect(page).not_to have_css("li")
  end

  it "renders each band with a muted heading and divided rows" do
    issue = render_with([
      build_stubbed(
        :issues_link_result,
        other_issue: build_stubbed(:issue, number: 1)
      )
    ])

    band = page.find("div#link_rows_issue_#{issue.id} > div")
    expect(band[:class].split).to include(
      "border-b", "border-line", "last:border-b-0", "px-4", "py-2"
    )
    expect(band.find("h3")[:class].split).to include(
      "text-xs", "font-medium", "text-fg-muted"
    )
    expect(band.find("ul")[:class].split).to include(
      "divide-y", "divide-line"
    )
    expect(page).not_to have_content("No links")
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

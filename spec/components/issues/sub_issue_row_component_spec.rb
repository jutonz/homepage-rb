require "rails_helper"

RSpec.describe Issues::SubIssueRowComponent, type: :component do
  it "carries the id of the Sub-issue on its item" do
    issue = build_stubbed(:issue)

    render_inline(described_class.new(issue:))

    expect(page.find("li")[:id]).to eq("sub_issue_row_issue_#{issue.id}")
    expect(page.find("li")[:id]).to eq(described_class.target_id(issue))
  end

  it "shows the identifier link, title and status" do
    project = build_stubbed(:issues_project, key: "P1")
    issue = build_stubbed(
      :issue, project:, number: 3, title: "<b>&", status: :done
    )

    render_inline(described_class.new(issue:))

    link = page.find("li a")
    expect(link[:href]).to eq(issue_path(issue))
    expect(link.text).to eq("P1-3")
    expect(page.find("li").text.squish).to eq("P1-3 <b>& Done")
    expect(page).not_to have_css("li b")
  end

  it "renders outside a request with the same id" do
    issue = create(:issue)

    html = ApplicationController.render(
      described_class.new(issue:), layout: false
    )

    row = Capybara.string(html).find("li")
    expect(row[:id]).to eq("sub_issue_row_issue_#{issue.id}")
    expect(row).to have_link(issue.identifier)
  end
end

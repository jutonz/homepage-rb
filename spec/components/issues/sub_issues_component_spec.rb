require "rails_helper"

RSpec.describe Issues::SubIssuesComponent, type: :component do
  it "renders nothing for an issue with no Sub-issues" do
    issue = create(:issue)

    render_inline(described_class.new(issue:))

    expect(page).not_to have_css("section")
    expect(page).not_to have_content("Sub-issues")
  end

  it "lists each Sub-issue with link, title and status" do
    user = create(:user)
    project = create(:issues_project, user:)
    parent = create(:issue, user:, project:)
    third = create(:issue, user:, project:, parent:, title: "<b>Third</b>")
    done = create(:issue, user:, project:, parent:, status: :done)
    create(:issue, user:, project:, title: "Unrelated")

    statements = sql_during do
      render_inline(described_class.new(issue: parent.reload))
    end
    projects_statements = statements.grep(/issues_projects/)

    expect(projects_statements.size).to eq(1)
    expect(page).to have_css("section h2", text: "Sub-issues")
    items = page.all("section li")
    expect(items.map { it.text.squish }).to eq([
      "#{third.identifier} <b>Third</b> Backlog",
      "#{done.identifier} #{done.title} Done"
    ])
    links = page.all("section li a")
    expect(links.map { it[:href] }).to eq(
      [issue_path(third), issue_path(done)]
    )
    expect(links.map(&:text)).to eq([third.identifier, done.identifier])
    expect(page).not_to have_css("section b")
    expect(links.map { it[:class].split }).to all(include("shrink-0"))
    expect(page.all("section li .whitespace-nowrap").size).to eq(2)
    expect(page).not_to have_css("section button, section [popover]")
  end

  it "orders by number, not by creation or title" do
    user = create(:user)
    project = create(:issues_project, user:)
    parent = create(:issue, user:, project:)
    a = create(:issue, user:, project:, parent:, title: "Zed")
    b = create(:issue, user:, project:, parent:, title: "Alpha")
    a.update_columns(number: 90)
    b.update_columns(number: 80)

    render_inline(described_class.new(issue: parent))

    ids = page.all("section li a").map(&:text)
    expect(ids).to eq([b.identifier, a.identifier])
  end

  it "lists only direct Sub-issues" do
    user = create(:user)
    project = create(:issues_project, user:)
    parent = create(:issue, user:, project:)
    child = create(:issue, user:, project:, parent:)
    create(:issue, user:, project:, parent: child)

    render_inline(described_class.new(issue: parent))

    expect(page.all("section li a").map(&:text)).to eq([child.identifier])
  end
end

require "rails_helper"

RSpec.describe Issues::SubIssuesComponent, type: :component do
  it "renders nothing for an issue with no Sub-issues" do
    issue = create(:issue)

    render_inline(described_class.new(issue:))

    expect(page).not_to have_css("section")
    expect(page).not_to have_content("Sub-issues")
    expect(described_class.target_id(issue)).to eq(
      "sub_issues_issue_#{issue.id}"
    )
  end

  it "names a container id that differs from the section id" do
    issue = build_stubbed(:issue)

    expect(described_class.container_id(issue)).to eq(
      "sub_issues_container_issue_#{issue.id}"
    )
    expect(described_class.container_id(issue))
      .not_to eq(described_class.target_id(issue))
  end

  it "gives the section the id of the Parent and each row its own" do
    user = create(:user)
    project = create(:issues_project, user:)
    parent = create(:issue, user:, project:)
    first = create(:issue, user:, project:, parent:)
    second = create(:issue, user:, project:, parent:)

    render_inline(described_class.new(issue: parent))

    expect(page).to have_css("section#sub_issues_issue_#{parent.id}", count: 1)
    expect(page.all("section li").map { it[:id] }).to eq([
      "sub_issue_row_issue_#{first.id}",
      "sub_issue_row_issue_#{second.id}"
    ])
    expect(described_class.target_id(parent)).to eq(
      "sub_issues_issue_#{parent.id}"
    )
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

  it "counts Done and Cancelled Sub-issues as closed" do
    user = create(:user)
    project = create(:issues_project, user:)
    parent = create(:issue, user:, project:)
    create_list(:issue, 2, user:, project:, parent:, status: :done)
    create(:issue, user:, project:, parent:, status: :cancelled)
    create(:issue, user:, project:, parent:, status: :in_review)
    child = create(:issue, user:, project:, parent:, status: :ready)
    create(:issue, user:, project:, parent: child, status: :done)

    render_inline(described_class.new(issue: parent.reload))

    expect(progress_text).to eq("3 of 5 closed")
    expect(page).to have_css("section h2", exact_text: "Sub-issues")
    expect(bar_widths).to eq(["width: 40.0%", "width: 20.0%"])
    bar = page.find("[data-sub-issue-progress-bar]")
    expect(bar[:"aria-hidden"]).to eq("true")
    expect(bar[:title]).to be_nil
    expect(page).not_to have_css("[data-sub-issue-progress-bar] *", text: /./)
    expect(page.text.scan("3 of 5 closed").size).to eq(1)
  end

  it "counts a Done only Sub-issue set" do
    parent = create(:issue)
    create(:issue, :sibling_of, sibling: parent, parent:, status: :done)
    create(:issue, :sibling_of, sibling: parent, parent:)

    render_inline(described_class.new(issue: parent))

    expect(progress_text).to eq("1 of 2 closed")
    expect(bar_widths).to eq(["width: 50.0%", "width: 0.0%"])
  end

  it "counts a Cancelled only Sub-issue set" do
    parent = create(:issue)
    create(:issue, :sibling_of, sibling: parent, parent:, status: :cancelled)
    create(:issue, :sibling_of, sibling: parent, parent:)

    render_inline(described_class.new(issue: parent))

    expect(progress_text).to eq("1 of 2 closed")
    expect(bar_widths).to eq(["width: 0.0%", "width: 50.0%"])
  end

  %w[backlog ready in_progress in_review].each do |status|
    it "does not count a #{status} Sub-issue as closed" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      create(:issue, user:, project:, parent:, status:)
      create(:issue, user:, project:, parent:, status: :done)

      render_inline(described_class.new(issue: parent))

      expect(progress_text).to eq("1 of 2 closed")
    end
  end

  it "ignores the status of a grandchild" do
    user = create(:user)
    project = create(:issues_project, user:)
    parent = create(:issue, user:, project:)
    child = create(:issue, user:, project:, parent:)
    create(:issue, user:, project:, parent: child, status: :done)
    create(:issue, user:, project:, parent: child)

    render_inline(described_class.new(issue: parent))

    expect(progress_text).to eq("0 of 1 closed")
  end

  it "shows an all grey bar when every Sub-issue is open" do
    user = create(:user)
    project = create(:issues_project, user:)
    parent = create(:issue, user:, project:)
    create_list(:issue, 2, user:, project:, parent:)

    render_inline(described_class.new(issue: parent))

    expect(progress_text).to eq("0 of 2 closed")
    expect(bar_widths).to eq(["width: 0.0%", "width: 0.0%"])
  end

  it "shows a full green bar when every Sub-issue is Done" do
    parent = create(:issue)
    2.times do
      create(:issue, :sibling_of, sibling: parent, parent:, status: :done)
    end

    render_inline(described_class.new(issue: parent))

    expect(progress_text).to eq("2 of 2 closed")
    expect(bar_widths).to eq(["width: 100.0%", "width: 0.0%"])
  end

  it "shows a full red bar when every Sub-issue is Cancelled" do
    parent = create(:issue)
    2.times do
      create(:issue, :sibling_of, sibling: parent, parent:, status: :cancelled)
    end

    render_inline(described_class.new(issue: parent))

    expect(progress_text).to eq("2 of 2 closed")
    expect(bar_widths).to eq(["width: 0.0%", "width: 100.0%"])
  end

  it "shows a full bar when Done and Cancelled Sub-issues are mixed" do
    parent = create(:issue)
    create(:issue, :sibling_of, sibling: parent, parent:, status: :done)
    2.times do
      create(:issue, :sibling_of, sibling: parent, parent:, status: :cancelled)
    end

    render_inline(described_class.new(issue: parent))

    expect(progress_text).to eq("3 of 3 closed")
    expect(bar_widths).to eq(["width: 33.33%", "width: 66.67%"])
  end

  it "shows one open Sub-issue as not closed" do
    parent = create(:issue)
    create(:issue, :sibling_of, sibling: parent, parent:)

    render_inline(described_class.new(issue: parent))

    expect(progress_text).to eq("0 of 1 closed")
  end

  %w[done cancelled].each do |status|
    it "shows one #{status} Sub-issue as closed" do
      parent = create(:issue)
      create(:issue, :sibling_of, sibling: parent, parent:, status:)

      render_inline(described_class.new(issue: parent))

      expect(progress_text).to eq("1 of 1 closed")
    end
  end

  it "rounds bar widths to two decimals" do
    user = create(:user)
    project = create(:issues_project, user:)
    parent = create(:issue, user:, project:)
    create(:issue, user:, project:, parent:, status: :done)
    create(:issue, user:, project:, parent:, status: :cancelled)
    create(:issue, user:, project:, parent:)

    render_inline(described_class.new(issue: parent))

    expect(bar_widths).to eq(["width: 33.33%", "width: 33.33%"])
  end

  it "makes no query beyond the three it made before" do
    user = create(:user)
    project = create(:issues_project, user:)
    parent = create(:issue, user:, project:)
    create(:issue, user:, project:, parent:, status: :done)
    create(:issue, user:, project:, parent:, status: :cancelled)
    create(:issue, user:, project:, parent:)

    statements = sql_during do
      render_inline(described_class.new(issue: parent.reload))
    end

    expect(statements.size).to eq(3)
    expect(progress_text).to eq("2 of 3 closed")
  end

  def progress_text
    page.find("[data-sub-issue-progress]").text.squish
  end

  def bar_widths
    page.all("[data-sub-issue-progress-bar] span").map { it[:style] }
  end

  it "renders outside a request with the ids of its Parent and rows" do
    user = create(:user)
    project = create(:issues_project, user:)
    parent = create(:issue, user:, project:)
    child = create(:issue, user:, project:, parent:)

    html = ApplicationController.render(
      described_class.new(issue: parent), layout: false
    )

    expect(Capybara.string(html)).to have_css(
      "section#sub_issues_issue_#{parent.id} " \
        "li#sub_issue_row_issue_#{child.id}",
      count: 1
    )
  end
end

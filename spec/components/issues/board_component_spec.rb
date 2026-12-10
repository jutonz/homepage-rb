require "rails_helper"

RSpec.describe Issues::BoardComponent, type: :component do
  def columns
    page.all("[data-role=board-column]")
  end

  it "renders a labelled column for each status in order" do
    component = described_class.new(issues: [])

    render_inline(component)

    expect(columns.map { it["aria-label"] }).to eq(
      ["Backlog", "Ready", "In Progress", "In Review", "Done", "Cancelled"]
    )
    expect(columns.map { it.find("h2").text }).to eq(
      columns.map { it["aria-label"] }
    )
    targets = page.all("[data-issue-board-target=column]")
    expect(targets.map { it["data-status"] }).to eq(Issue.statuses.keys)
    expect(page).not_to have_css("[data-role=issue]")
  end

  it "puts each card in the column of its status, in the given order" do
    project = build_stubbed(:issues_project, key: "P1")
    first = build_stubbed(:issue, project:, number: 1, title: "First")
    second = build_stubbed(:issue, project:, number: 2, title: "Second")
    done = build_stubbed(
      :issue, project:, number: 3, title: "Third", status: :done
    )
    component = described_class.new(issues: [first, done, second])

    render_inline(component)

    backlog = page.find("[data-status=backlog]")
    closed = page.find("[data-status=done]")
    expect(backlog.all("[data-role=issue]").map { it.text.squish }).to eq(
      ["P1-1 First", "P1-2 Second"]
    )
    expect(closed.all("[data-role=issue]").map { it.text.squish }).to eq(
      ["P1-3 Third"]
    )
    expect(page.find("[data-status=ready]")).not_to have_css(
      "[data-role=issue]"
    )
  end

  it "gives each card its id, links and no browser drag" do
    project = build_stubbed(:issues_project, key: "P1")
    issue = build_stubbed(:issue, project:, number: 1, title: "First")
    component = described_class.new(issues: [issue])

    render_inline(component)

    card = page.find("[data-role=issue]")
    expect(card["data-issue-id"]).to eq(issue.id.to_s)
    expect(card["data-position-url"]).to eq(issue_position_path(issue))
    expect(card["href"]).to eq(issue_path(issue))
    expect(card["draggable"]).to eq("false")
    expect(card).to have_css("span.text-gray-500", text: "P1-1")
  end

  it "binds the Stimulus controller and the move keys" do
    component = described_class.new(issues: [])

    render_inline(component)

    root = page.find("[data-controller='issue-board']")
    expect(root["data-action"]).to eq("keydown@window->issue-board#navigate")
  end

  it "fills the height and scrolls each list on its own" do
    component = described_class.new(issues: [])

    render_inline(component)

    root = page.find("[data-controller='issue-board']")
    expect(root[:class].split).to include(
      "flex", "flex-col", "flex-1", "min-h-100", "-mb-4", "overflow-x-auto"
    )
    expect(root.find("> div")[:class].split).to include(
      "flex-1", "min-h-0"
    )
    column = page.first("[data-role=board-column]")
    expect(column.find("h2")[:class].split).to include("px-4", "pt-3")
    list = column.find("[data-issue-board-target=column]")
    expect(list[:class].split).to include(
      "flex-1", "min-h-0", "overflow-y-auto", "px-2", "pt-1", "pb-4",
      "scroll-py-2"
    )
    expect(list[:class].split).not_to include("min-h-24")
  end

  it "carries a hidden failure flash for the client" do
    component = described_class.new(issues: [])

    render_inline(component)

    flashes = Nokogiri::HTML5.fragment(rendered_content).css(
      "template[data-issue-board-target=failure] div.fixed " \
      "[data-role=flash]"
    )
    expect(flashes.map { [it.text, it["data-flash-type"]] }).to eq(
      [["Could not move the Issue.", "alert"]]
    )
  end
end

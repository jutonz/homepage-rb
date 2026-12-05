require "rails_helper"

RSpec.describe Issues::IssueListComponent, type: :component do
  def root
    page.find("[data-controller='issue-list']")
  end

  it "renders a row for each issue with its id and position url" do
    project = build_stubbed(:issues_project, key: "P1")
    first = build_stubbed(:issue, project:, number: 1, title: "First")
    second = build_stubbed(:issue, project:, number: 2, title: "Second")
    component = described_class.new(
      issues: [first, second], neighbors: build(:page_neighbors)
    )

    render_inline(component)

    rows = page.all("[data-role=issue]")
    expect(rows.map { it.text.squish }).to eq(
      ["P1-1 First Backlog", "P1-2 Second Backlog"]
    )
    expect(rows.map { it["data-issue-id"] }).to eq(
      [first.id.to_s, second.id.to_s]
    )
    expect(rows.map { it["data-position-url"] }).to eq(
      [issue_position_path(first), issue_position_path(second)]
    )
    expect(rows.map { it["href"] }).to eq(
      [issue_path(first), issue_path(second)]
    )
    expect(rows.map { it["data-issue-list-target"] }.uniq).to eq(["row"])
  end

  it "binds both the focus keys and the reorder keys" do
    component = described_class.new(
      issues: [], neighbors: build(:page_neighbors)
    )

    render_inline(component)

    expect(root["data-action"].split).to eq(
      [
        "keydown@window->issue-list#move",
        "keydown@window->issue-list#reorder"
      ]
    )
  end

  it "exposes the ids of the neighbours on other pages" do
    component = described_class.new(
      issues: [],
      neighbors: build(:page_neighbors, previous_id: 4, next_id: 9)
    )

    render_inline(component)

    expect(root["data-issue-list-previous-id-value"]).to eq("4")
    expect(root["data-issue-list-next-id-value"]).to eq("9")
  end

  it "leaves the neighbour values blank when there are none" do
    component = described_class.new(
      issues: [], neighbors: build(:page_neighbors)
    )

    render_inline(component)

    expect(root["data-issue-list-previous-id-value"]).to eq("")
    expect(root["data-issue-list-next-id-value"]).to eq("")
  end

  it "carries a hidden failure flash for the client" do
    component = described_class.new(
      issues: [], neighbors: build(:page_neighbors)
    )

    render_inline(component)

    flashes = Nokogiri::HTML5.fragment(rendered_content).css(
      "template[data-issue-list-target=failure] div.fixed [data-role=flash]"
    )
    expect(flashes.map { [it.text, it["data-flash-type"]] }).to eq(
      [["Could not move the Issue.", "alert"]]
    )
  end
end

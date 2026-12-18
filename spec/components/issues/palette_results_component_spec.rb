require "rails_helper"

RSpec.describe Issues::PaletteResultsComponent, type: :component do
  def search_for(issues: [], projects: [], query: "q")
    search = Issues::PaletteSearch.new(
      issues: Issue.none, projects: Issues::Project.none, query:
    )
    allow(search).to receive_messages(issues:, projects:)
    search
  end

  it "renders a frame that breaks out of itself" do
    component = described_class.new(search: search_for)

    render_inline(component)

    expect(page).to have_css(
      "turbo-frame#command_palette_results[target='_top']"
    )
  end

  it "lists projects then issues, each as a result link" do
    project = build_stubbed(:issues_project, name: "Infra", key: "INF")
    issue = build_stubbed(:issue, project:, title: "Disk full", number: 3)
    component = described_class.new(
      search: search_for(issues: [issue], projects: [project])
    )

    render_inline(component)

    headings = page.all("h4").map { it.text.squish }
    results = page.all("[data-role=palette-result]")
    expect(headings).to eq(["Projects", "Issues"])
    expect(results.map { it.text.squish }).to eq(
      ["INF Infra", "INF-3 Disk full"]
    )
    expect(results.map { it[:href] }).to eq(
      [project_path(project), issue_path(issue)]
    )
    expect(page).not_to have_css("[data-role=palette-empty]")
    results.each do |result|
      expect(result[:class].split).to include(
        "data-active:bg-sky-100", "dark:data-active:bg-sky-950"
      )
    end
  end

  it "omits the heading of an empty group" do
    project = build_stubbed(:issues_project)
    component = described_class.new(search: search_for(projects: [project]))

    render_inline(component)

    expect(page).to have_css("h4", text: "Projects")
    expect(page).not_to have_css("h4", text: "Issues")
    expect(page).not_to have_css("[data-role=palette-empty]")
  end

  it "shows the empty message when a query matches nothing" do
    component = described_class.new(search: search_for(query: "zzz"))

    render_inline(component)

    expect(page).to have_css(
      "[data-role=palette-empty]",
      text: 'No Issues or Projects match "zzz"'
    )
    expect(page).not_to have_css("[data-role=palette-result]")
  end

  it "shows no message for an empty query" do
    component = described_class.new(search: search_for(query: ""))

    render_inline(component)

    expect(page).not_to have_css("[data-role=palette-empty]")
  end

  it "shows no message when only an issue matches" do
    issue = build_stubbed(:issue)
    component = described_class.new(search: search_for(issues: [issue]))

    render_inline(component)

    expect(page).to have_css("[data-role=palette-result]", count: 1)
    expect(page).not_to have_css("h4", text: "Projects")
    expect(page).not_to have_css("[data-role=palette-empty]")
  end
end

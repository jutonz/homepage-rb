require "rails_helper"

RSpec.describe "Issue routes", type: :routing do
  it "routes new and create under a project" do
    expect(get: "/projects/1/issues/new").to route_to(
      controller: "issues",
      action: "new",
      project_id: "1"
    )
    expect(post: "/projects/1/issues").to route_to(
      controller: "issues",
      action: "create",
      project_id: "1"
    )
  end

  it "routes a key or identifier with a dot, space or slash" do
    expect(get: "/issues/v1.5-1").to route_to(
      controller: "issues", action: "show", id: "v1.5-1"
    )
    expect(get: "/projects/In-fra%20x").to route_to(
      controller: "issues/projects", action: "show", id: "In-fra x"
    )
    expect(get: "/issues/a%2Fb-1/comments/6/edit").to route_to(
      controller: "issues/comments",
      action: "edit",
      issue_id: "a/b-1",
      id: "6"
    )
    expect(get: "/projects/a%2Fb/board_columns/done").to route_to(
      controller: "issues/board_columns",
      action: "show",
      project_id: "a/b",
      status: "done"
    )
  end

  it "keeps the new and edit Project routes ahead of show" do
    expect(get: "/projects/new").to route_to(
      controller: "issues/projects", action: "new"
    )
    expect(get: "/projects/HPRB/edit").to route_to(
      controller: "issues/projects", action: "edit", id: "HPRB"
    )
  end

  it "builds percent-encoded paths for a key with a slash" do
    project = build_stubbed(:issues_project, key: "a/b")
    issue = build_stubbed(:issue, project:, number: 1)

    expect(project_path(project)).to eq("/projects/a%2Fb")
    expect(issue_path(issue)).to eq("/issues/a%2Fb-1")
  end

  it "has no flat new or create address" do
    expect(get: "/issues/new").to route_to(
      controller: "issues",
      action: "show",
      id: "new"
    )
    expect(post: "/issues").not_to be_routable
  end
end

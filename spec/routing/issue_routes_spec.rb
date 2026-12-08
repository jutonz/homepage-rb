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

  it "has no flat new or create address" do
    expect(get: "/issues/new").to route_to(
      controller: "issues",
      action: "show",
      id: "new"
    )
    expect(post: "/issues").not_to be_routable
  end
end

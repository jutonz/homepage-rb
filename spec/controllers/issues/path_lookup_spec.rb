require "rails_helper"

RSpec.describe Issues::PathLookup, type: :model do
  def request_for(method, path_parameters, query = "")
    ActionDispatch::TestRequest.create(
      "REQUEST_METHOD" => method, "QUERY_STRING" => query
    ).tap { it.path_parameters = path_parameters }
  end

  describe "#issue" do
    it "raises with the identifier path and query for a numeric GET" do
      issue = create(:issue, project_key: "HPRB")
      request = request_for(
        "GET",
        {controller: "issues", action: "show", id: issue.id.to_s},
        "x=1"
      )
      lookup = described_class.new(request:, user: issue.user)

      expect { lookup.issue(:id) }.to raise_error(
        described_class::NonCanonicalPath,
        "/issues/HPRB-#{issue.number}?x=1"
      )
    end

    it "raises for an identifier in the wrong case on a GET" do
      issue = create(:issue, project_key: "HPRB")
      request = request_for(
        "GET",
        {controller: "issues", action: "show",
         id: "hprb-#{issue.number}"}
      )
      lookup = described_class.new(request:, user: issue.user)

      expect { lookup.issue(:id) }.to raise_error(
        described_class::NonCanonicalPath, "/issues/HPRB-#{issue.number}"
      )
    end

    it "returns the Issue for a GET at its canonical identifier" do
      issue = create(:issue)
      request = request_for(
        "GET",
        {controller: "issues", action: "show", id: issue.identifier}
      )
      lookup = described_class.new(request:, user: issue.user)

      found = lookup.issue(:id)

      expect(found).to eq(issue)
    end

    it "returns the Issue for a PATCH at its numeric id" do
      issue = create(:issue)
      request = request_for(
        "PATCH",
        {controller: "issues", action: "update", id: issue.id.to_s}
      )
      lookup = described_class.new(request:, user: issue.user)

      found = lookup.issue(:id)

      expect(found).to eq(issue)
    end
  end

  describe "#project" do
    it "raises with the key path and no question mark without a query" do
      project = create(:issues_project, key: "HPRB")
      request = request_for(
        "GET",
        {controller: "issues/projects", action: "show",
         id: project.id.to_s}
      )
      lookup = described_class.new(request:, user: project.user)

      expect { lookup.project(:id) }.to raise_error(
        described_class::NonCanonicalPath, "/projects/HPRB"
      )
    end
  end
end

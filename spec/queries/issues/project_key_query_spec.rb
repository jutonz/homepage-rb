require "rails_helper"

RSpec.describe Issues::ProjectKeyQuery, ".call" do
  %w[InFra INFRA].each do |key|
    it "finds a project by the key #{key}" do
      user = create(:user)
      project = create(:issues_project, user:, key: "InFra")
      create(:issues_project, user:, key: "OTHER")

      found = described_class.call(
        projects: Issues::Project.where(user:), key:
      )

      expect(found).to eql(project)
    end
  end

  ["SECRET", ""].each do |key|
    it "raises for the out-of-scope or blank key #{key.inspect}" do
      user = create(:user)
      create(:issues_project, user:, key: "INFRA")
      create(:issues_project, key: "SECRET")
      projects = Issues::Project.where(user:)

      expect { described_class.call(projects:, key:) }.to raise_error(
        described_class::UnknownProject, "Project not found"
      )
    end
  end

  it "keeps the error apart from record-not-found" do
    expect(described_class::UnknownProject.superclass).to eql(StandardError)
  end

  describe ".find_by" do
    it "finds a project by the key, ignoring case" do
      user = create(:user)
      project = create(:issues_project, user:, key: "InFra")

      found = described_class.find_by(
        projects: Issues::Project.where(user:), key: "INFRA"
      )

      expect(found).to eql(project)
    end

    it "returns nil for a key that no project in scope holds" do
      user = create(:user)
      create(:issues_project, user:, key: "INFRA")
      create(:issues_project, key: "SECRET")

      found = described_class.find_by(
        projects: Issues::Project.where(user:), key: "SECRET"
      )

      expect(found).to be_nil
    end
  end
end

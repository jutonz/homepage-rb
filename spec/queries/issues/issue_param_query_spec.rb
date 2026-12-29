require "rails_helper"

RSpec.describe Issues::IssueParamQuery, ".call" do
  it "finds an issue by its database id" do
    user = create(:user)
    issue = create(:issue, user:)
    create(:issue, user:)

    found = described_class.call(
      issues: Issue.where(user:), param: issue.id.to_s
    )

    expect(found).to eql(issue)
  end

  it "finds an issue by its identifier, ignoring case" do
    user = create(:user)
    project = create(:issues_project, user:, key: "InFra")
    issue = create(:issue, user:, project:)
    create(:issue, user:, project:)

    found = described_class.call(
      issues: Issue.where(user:), param: "INFRA-#{issue.number}"
    )

    expect(found).to eql(issue)
  end

  it "reads a param with digits and a letter as an identifier" do
    user = create(:user)
    issue = create(:issue, user:)

    expect do
      described_class.call(issues: Issue.where(user:), param: "#{issue.id}a")
    end.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "raises for the database id of an issue out of scope" do
    user = create(:user)
    stranger = create(:issue)

    expect do
      described_class.call(
        issues: Issue.where(user:), param: stranger.id.to_s
      )
    end.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "raises for the identifier of an issue out of scope" do
    user = create(:user)
    stranger = create(:issue)

    expect do
      described_class.call(
        issues: Issue.where(user:), param: stranger.identifier
      )
    end.to raise_error(ActiveRecord::RecordNotFound)
  end
end

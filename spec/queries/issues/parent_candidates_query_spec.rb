require "rails_helper"

RSpec.describe Issues::ParentCandidatesQuery, ".call" do
  it "keeps Issues of the project, never the issue or its descendants" do
    user = create(:user)
    project = create(:issues_project, user:)
    issue = create(:issue, user:, project:)
    child = create(:issue, user:, project:, parent: issue)
    create(:issue, user:, project:, parent: child, status: :done)
    open = create(:issue, user:, project:, status: :in_progress)
    done = create(:issue, user:, project:, status: :done)
    gone = create(:issue, user:, project:, status: :cancelled)
    create(:issue, user:, status: :done)
    theirs = create(:issue, status: :done)
    scope = Issue.where(user:)

    result = described_class.call(issues: scope, issue:)

    expect(result).to contain_exactly(open, done, gone)
    expect(result).not_to include(theirs)
  end

  it "lists only what the given scope allows" do
    user = create(:user)
    project = create(:issues_project, user:)
    issue = create(:issue, user:, project:)
    allowed = create(:issue, user:, project:)
    create(:issue, user:, project:)

    result = described_class.call(
      issues: Issue.where(id: allowed.id), issue:
    )

    expect(result).to contain_exactly(allowed)
  end
end

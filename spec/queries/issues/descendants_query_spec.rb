require "rails_helper"

RSpec.describe Issues::DescendantsQuery, ".call" do
  it "returns the issue and every descendant at any depth" do
    user = create(:user)
    project = create(:issues_project, user:)
    root = create(:issue, user:, project:)
    child = create(:issue, user:, project:, parent: root)
    grandchild = create(:issue, user:, project:, parent: child)
    create(:issue, user:, project:)
    create(:issue, user:, project:, parent: create(:issue, user:, project:))

    result = described_class.call(issue: root)

    expect(result).to be_a(ActiveRecord::Relation)
    expect(result).to contain_exactly(root, child, grandchild)
  end

  it "returns only the issue when it has no Sub-issues" do
    issue = create(:issue)

    expect(described_class.call(issue:)).to contain_exactly(issue)
  end

  it "stops on a looped chain" do
    user = create(:user)
    project = create(:issues_project, user:)
    a = create(:issue, user:, project:)
    b = create(:issue, user:, project:, parent: a)
    Issue.where(id: a.id).update_all(parent_id: b.id)

    expect(described_class.call(issue: a)).to contain_exactly(a, b)
  end
end

require "rails_helper"

RSpec.describe Issues::SubIssuesQuery, ".call" do
  it "groups direct Sub-issues under the id of their Parent" do
    user = create(:user)
    project = create(:issues_project, user:)
    parent = create(:issue, user:, project:)
    other = create(:issue, user:, project:)
    first = create(:issue, user:, project:, parent:)
    second = create(:issue, user:, project:, parent:, status: :done)
    third = create(:issue, user:, project:, parent: other)

    result = described_class.call(issues: [parent, other])

    expect(result.keys).to contain_exactly(parent.id, other.id)
    expect(result.fetch(parent.id)).to eq([first, second])
    expect(result.fetch(other.id)).to eq([third])
  end

  it "leaves a grandchild out of its grandparent's list" do
    user = create(:user)
    project = create(:issues_project, user:)
    grandparent = create(:issue, user:, project:)
    child = create(:issue, user:, project:, parent: grandparent)
    grandchild = create(:issue, user:, project:, parent: child)

    result = described_class.call(issues: [grandparent, child])

    expect(result).to eq(
      {grandparent.id => [child], child.id => [grandchild]}
    )
  end

  it "gives no entry to an Issue without Sub-issues" do
    user = create(:user)
    project = create(:issues_project, user:)
    lone = create(:issue, user:, project:)
    create(:issue, user:, project:, parent: create(:issue, user:, project:))

    result = described_class.call(issues: [lone])

    expect(result).to eq({})
  end

  it "orders Sub-issues by number when number order differs from id order" do
    user = create(:user)
    project = create(:issues_project, user:, key: "P")
    parent = create(:issue, user:, project:)
    [10, 2, 5].each do |number|
      create(:issue, user:, project:, parent:).update_columns(number:)
    end

    result = described_class.call(issues: [parent])

    expect(result.fetch(parent.id).map(&:number)).to eq([2, 5, 10])
  end

  it "returns nothing for no Issues" do
    expect(described_class.call(issues: [])).to eq({})
  end

  it "loads the project of every Sub-issue with the Sub-issues" do
    user = create(:user)
    project = create(:issues_project, user:)
    parent = create(:issue, user:, project:)
    create_list(:issue, 3, user:, project:, parent:)

    result = described_class.call(issues: [parent])
    statements = sql_during { result.fetch(parent.id).map(&:identifier) }

    expect(result.fetch(parent.id).size).to eq(3)
    expect(statements).to eq([])
  end
end

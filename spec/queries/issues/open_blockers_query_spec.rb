require "rails_helper"

RSpec.describe Issues::OpenBlockersQuery, ".call" do
  def link(blocker, blocked, type = :blocks)
    create(:issues_link, source_issue: blocker, target_issue: blocked,
      link_type: type)
  end

  it "groups each open blocker under the id of the Issue it blocks" do
    user = create(:user)
    project = create(:issues_project, user:)
    blocked = create(:issue, user:, project:)
    other = create(:issue, user:, project:)
    first = create(:issue, user:, project:, status: :in_review)
    second = create(:issue, user:, project:)
    link(first, blocked)
    link(second, blocked)
    link(second, other)

    result = described_class.call(issues: [blocked, other, first, second])

    expect(result.keys).to contain_exactly(blocked.id, other.id)
    expect(result.fetch(blocked.id)).to eq([first, second])
    expect(result.fetch(other.id)).to eq([second])
  end

  it "keeps a blocker open in every open status" do
    user = create(:user)
    project = create(:issues_project, user:)
    blocked = create(:issue, user:, project:)
    blockers = %i[backlog ready in_progress in_review].map do |status|
      create(:issue, user:, project:, status:).tap { link(it, blocked) }
    end

    result = described_class.call(issues: [blocked])

    expect(result.fetch(blocked.id)).to eq(blockers)
  end

  it "orders blockers by number when number order differs from id order" do
    user = create(:user)
    project = create(:issues_project, user:, key: "P")
    blocked = create(:issue, user:, project:, number: 1)
    [10, 2, 5].each do |number|
      create(:issue, user:, project:).tap do
        it.update_columns(number:)
        link(it, blocked)
      end
    end

    result = described_class.call(issues: [blocked])

    expect(result.fetch(blocked.id).map(&:number)).to eq([2, 5, 10])
  end

  it "gives no entry to an Issue whose only blockers are closed" do
    user = create(:user)
    project = create(:issues_project, user:)
    one_done = create(:issue, user:, project:)
    two_done = create(:issue, user:, project:)
    one_cancelled = create(:issue, user:, project:)
    done = create(:issue, user:, project:, status: :done)
    other_done = create(:issue, user:, project:, status: :done)
    cancelled = create(:issue, user:, project:, status: :cancelled)
    link(done, one_done)
    link(done, two_done)
    link(other_done, two_done)
    link(cancelled, one_cancelled)

    result = described_class.call(
      issues: [one_done, two_done, one_cancelled]
    )

    expect(result).to eq({})
  end

  it "drops Done and Cancelled blockers and keeps the open one" do
    user = create(:user)
    project = create(:issues_project, user:)
    blocked = create(:issue, user:, project:)
    only_closed = create(:issue, user:, project:)
    open = create(:issue, user:, project:)
    done = create(:issue, user:, project:, status: :done)
    cancelled = create(:issue, user:, project:, status: :cancelled)
    link(open, blocked)
    link(done, blocked)
    link(cancelled, blocked)
    link(done, only_closed)
    link(cancelled, only_closed)

    result = described_class.call(issues: [blocked, only_closed])

    expect(result).to eq({blocked.id => [open]})
  end

  it "drops a blocker in another Project of the same user" do
    user = create(:user)
    project = create(:issues_project, user:)
    other_project = create(:issues_project, user:)
    blocked = create(:issue, user:, project:)
    kept = create(:issue, user:, project:)
    foreign = create(:issue, user:, project: other_project)
    link(kept, blocked)
    link(foreign, blocked)
    alone = create(:issue, user:, project:)
    link(create(:issue, user:, project: other_project), alone)

    result = described_class.call(issues: [blocked, alone])

    expect(result).to eq({blocked.id => [kept]})
  end

  it "gives a closed Issue no entry even with an open blocker" do
    user = create(:user)
    project = create(:issues_project, user:)
    blocker = create(:issue, user:, project:)
    done = create(:issue, user:, project:, status: :done)
    cancelled = create(:issue, user:, project:, status: :cancelled)
    open = create(:issue, user:, project:)
    link(blocker, done)
    link(blocker, cancelled)
    link(blocker, open)

    result = described_class.call(issues: [done, cancelled, open, blocker])

    expect(result).to eq({open.id => [blocker]})
  end

  it "ignores Related and Duplicate links on either side" do
    user = create(:user)
    project = create(:issues_project, user:)
    a = create(:issue, user:, project:)
    b = create(:issue, user:, project:)
    c = create(:issue, user:, project:)
    link(a, b, :related)
    link(a, c, :duplicate)

    result = described_class.call(issues: [a, b, c])

    expect(result).to eq({})
  end

  it "marks only the target of a Blocks link" do
    user = create(:user)
    project = create(:issues_project, user:)
    a = create(:issue, user:, project:)
    b = create(:issue, user:, project:)
    link(a, b)

    result = described_class.call(issues: [a, b])

    expect(result).to eq({b.id => [a]})
  end

  it "returns nothing for no Issues" do
    expect(described_class.call(issues: [])).to eq({})
  end

  it "ignores a Blocks link to an Issue that is not in the given Issues" do
    user = create(:user)
    project = create(:issues_project, user:)
    blocker = create(:issue, user:, project:)
    outside = create(:issue, user:, project:)
    inside = create(:issue, user:, project:)
    link(blocker, outside)
    link(blocker, inside)

    result = described_class.call(issues: [inside])

    expect(result).to eq({inside.id => [blocker]})
  end

  it "loads the project of every blocker with the blockers" do
    user = create(:user)
    project = create(:issues_project, user:)
    blocked = create(:issue, user:, project:)
    blockers = create_list(:issue, 3, user:, project:)
    blockers.each { link(it, blocked) }

    result = described_class.call(issues: [blocked])
    statements = sql_during { result.fetch(blocked.id).map(&:identifier) }

    expect(result.fetch(blocked.id).size).to eq(3)
    expect(statements).to eq([])
  end
end

require "rails_helper"

RSpec.describe Issues::LinkCandidatesQuery, ".call" do
  it "drops Issues linked by the chosen Link type, either direction" do
    user = create(:user)
    current = create(:issue, user:)
    blocked = create(:issue, user:)
    blocker = create(:issue, user:)
    related = create(:issue, user:)
    closed = create(:issue, user:, status: "done")
    create(:issues_link, source_issue: current, target_issue: blocked)
    create(:issues_link, source_issue: blocker, target_issue: current)
    create(:issues_link, :related, source_issue: related, target_issue: current)
    scope = Issue.where(user:)

    blocks = described_class.call(issues: scope, issue: current, type: "blocks")
    blocked_by = described_class.call(
      issues: scope, issue: current, type: "blocked_by"
    )
    related_to = described_class.call(
      issues: scope, issue: current, type: "related"
    )
    duplicate = described_class.call(
      issues: scope, issue: current, type: "duplicate_of"
    )

    expect(blocks).to contain_exactly(related, closed)
    expect(blocked_by).to contain_exactly(related, closed)
    expect(related_to).to contain_exactly(blocked, blocker, closed)
    expect(duplicate).to contain_exactly(blocked, blocker, related, closed)
  end

  it "keeps an Issue linked by the chosen type only to another Issue" do
    user = create(:user)
    current = create(:issue, user:)
    elsewhere = create(:issue, user:)
    third = create(:issue, user:)
    create(:issues_link, source_issue: elsewhere, target_issue: third)
    scope = Issue.where(user:)

    result = described_class.call(issues: scope, issue: current, type: "blocks")

    expect(result).to contain_exactly(elsewhere, third)
  end

  it "drops an Issue related to the current one in either stored direction" do
    user = create(:user)
    current = create(:issue, user:)
    from_current = create(:issue, user:)
    to_current = create(:issue, user:)
    other = create(:issue, user:)
    create(
      :issues_link, :related, source_issue: current, target_issue: from_current
    )
    create(
      :issues_link, :related, source_issue: to_current, target_issue: current
    )
    scope = Issue.where(user:)

    result = described_class.call(
      issues: scope, issue: current, type: "related"
    )

    expect(result).to contain_exactly(other)
  end

  it "drops only the current Issue for an unknown or empty type" do
    user = create(:user)
    current = create(:issue, user:)
    linked = create(:issue, user:)
    create(:issues_link, source_issue: current, target_issue: linked)
    scope = Issue.where(user:)

    bogus = described_class.call(issues: scope, issue: current, type: "bogus")
    missing = described_class.call(issues: scope, issue: current, type: "")

    expect(bogus).to contain_exactly(linked)
    expect(missing).to contain_exactly(linked)
  end

  it "lists only what the given scope allows" do
    user = create(:user)
    current = create(:issue, user:)
    allowed = create(:issue, user:)
    create(:issue)

    result = described_class.call(
      issues: Issue.where(id: [current.id, allowed.id]),
      issue: current,
      type: "blocks"
    )

    expect(result).to contain_exactly(allowed)
  end
end

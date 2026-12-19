require "rails_helper"

RSpec.describe Issues::TimelineQuery do
  it "merges Comments and entries oldest first" do
    issue = create(:issue)
    t = Time.zone.parse("2026-12-08 12:00")
    late = create(:issues_comment, issue:, created_at: t + 3.minutes)
    early = create(:issues_activity_entry, issue:, created_at: t)
    middle = create(:issues_comment, issue:, created_at: t + 1.minute)
    other = create(:issues_comment, created_at: t)

    result = described_class.call(issue:)

    expect(result).to eq([early, middle, late])
    expect(result).not_to include(other)
  end

  it "puts an entry before a Comment at an equal time" do
    issue = create(:issue)
    t = Time.zone.parse("2026-12-08 12:00")
    comment = create(:issues_comment, issue:, created_at: t)
    entry = create(:issues_activity_entry, issue:, created_at: t)

    result = described_class.call(issue:)

    expect(result).to eq([entry, comment])
  end

  it "puts the created entry before a Comment and a later entry" do
    issue = create(:issue)
    t = Time.zone.parse("2026-12-08 12:00")
    comment = create(:issues_comment, issue:, created_at: t)
    created = create(
      :issues_activity_entry, :created, issue:, created_at: t
    )
    status = create(:issues_activity_entry, issue:, created_at: t + 1.second)

    result = described_class.call(issue:)

    expect(result).to eq([created, comment, status])
  end

  it "breaks a tie inside one kind by id" do
    issue = create(:issue)
    t = Time.zone.parse("2026-12-08 12:00")
    first = create(:issues_comment, issue:, created_at: t)
    second = create(:issues_comment, issue:, created_at: t)

    result = described_class.call(issue:)

    expect(result).to eq([first, second])
  end

  it "does not move a Comment when it is edited" do
    issue = create(:issue)
    t = Time.zone.parse("2026-12-08 12:00")
    comment = create(:issues_comment, issue:, created_at: t)
    entry = create(:issues_activity_entry, issue:, created_at: t + 1.minute)

    comment.update!(body: "Edited", updated_at: t + 2.minutes)

    expect(described_class.call(issue:)).to eq([comment, entry])
  end

  it "returns an empty list for an Issue with no items" do
    expect(described_class.call(issue: create(:issue))).to eq([])
  end
end

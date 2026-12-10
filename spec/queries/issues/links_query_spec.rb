require "rails_helper"

RSpec.describe Issues::LinksQuery, ".call" do
  def summary(results)
    results.map { [it.type, it.other_issue.identifier] }
  end

  it "reads each link from the side of the issue" do
    user = create(:user)
    a, b, c, d = create_list(:issue, 4, user:)
    blocks = create(:issues_link, source_issue: a, target_issue: b)
    create(:issues_link, source_issue: c, target_issue: a)
    create(:issues_link, :related, source_issue: a, target_issue: d)
    create(:issues_link, :related, source_issue: b, target_issue: a)
    create(:issues_link, source_issue: b, target_issue: d)

    from_a = described_class.call(issue: a)

    expect(from_a.first.link).to eq(blocks)
    expect(summary(from_a)).to eq([
      ["blocks", b.identifier],
      ["blocked_by", c.identifier],
      ["related", d.identifier],
      ["related", b.identifier]
    ])
  end

  it "orders by group, then oldest link first" do
    user = create(:user)
    a, b, c, d, e = create_list(:issue, 5, user:)
    create(
      :issues_link, :related, source_issue: e, target_issue: a,
      created_at: 5.days.ago
    )
    create(
      :issues_link, source_issue: d, target_issue: a,
      created_at: 1.day.ago
    )
    create(
      :issues_link, source_issue: b, target_issue: a,
      created_at: 3.days.ago
    )
    create(
      :issues_link, source_issue: a, target_issue: c,
      created_at: 2.days.ago
    )
    create(
      :issues_link, :related, source_issue: a, target_issue: d,
      created_at: 4.days.ago
    )

    results = described_class.call(issue: a)

    expect(summary(results)).to eq([
      ["blocks", c.identifier],
      ["blocked_by", b.identifier],
      ["blocked_by", d.identifier],
      ["related", e.identifier],
      ["related", d.identifier]
    ])
  end

  it "reads and orders Duplicate links from each side" do
    user = create(:user)
    a, b, c, d = create_list(:issue, 4, user:)
    create(:issues_link, :duplicate, source_issue: c, target_issue: a)
    create(:issues_link, :duplicate, source_issue: a, target_issue: b)
    create(:issues_link, :related, source_issue: a, target_issue: d)
    create(:issues_link, source_issue: a, target_issue: d)

    from_a = described_class.call(issue: a)
    from_b = described_class.call(issue: b)

    expect(summary(from_a)).to eq([
      ["blocks", d.identifier],
      ["related", d.identifier],
      ["duplicate_of", b.identifier],
      ["duplicated_by", c.identifier]
    ])
    expect(summary(from_b)).to eq([["duplicated_by", a.identifier]])
  end

  it "breaks a tie on creation time by id across both sides" do
    user = create(:user)
    a, d, e = create_list(:issue, 3, user:)
    time = Time.zone.parse("2026-12-01 10:00")
    create(
      :issues_link, :related, source_issue: e, target_issue: a,
      created_at: time
    )
    create(
      :issues_link, :related, source_issue: a, target_issue: d,
      created_at: time
    )

    results = described_class.call(issue: a)

    expect(summary(results)).to eq([
      ["related", e.identifier], ["related", d.identifier]
    ])
  end

  it "reads in six queries, however many links there are" do
    user = create(:user)
    a, *others = create_list(:issue, 5, user:)
    others.first(2).each do
      create(:issues_link, source_issue: a, target_issue: it)
    end
    others.last(2).each do
      create(:issues_link, source_issue: it, target_issue: a)
    end
    queries = []
    counter = ->(*_, payload) {
      queries << payload[:sql] unless payload[:name] == "SCHEMA"
    }

    results = ActiveSupport::Notifications.subscribed(
      counter, "sql.active_record"
    ) do
      described_class.call(issue: a).each { it.other_issue.identifier }
    end

    expect(results.size).to eq(4)
    expect(queries.size).to eq(6)
  end

  it "reads the new identifier after a key change" do
    user = create(:user)
    a, b = create_pair(:issue, user:)
    create(:issues_link, source_issue: a, target_issue: b)

    original = b.identifier
    before_change = summary(described_class.call(issue: a))
    b.project.update!(key: "NEWKEY")
    renamed = summary(described_class.call(issue: a.reload))

    expect(before_change).to eq([["blocks", original]])
    expect(renamed).to eq([["blocks", "NEWKEY-1"]])
  end
end

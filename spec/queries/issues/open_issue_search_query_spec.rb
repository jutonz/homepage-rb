require "rails_helper"

RSpec.describe Issues::OpenIssueSearchQuery do
  def call(user, query)
    described_class.call(
      issues: IssuePolicy.scope_for(user),
      projects: Issues::ProjectPolicy.scope_for(user),
      query:
    ).to_a
  end

  it "returns no Issues for a blank query, nil or only spaces" do
    user = create(:user)
    create(:issue, user:, title: "Anything")

    results = [
      call(user, ""), call(user, "   "), call(user, nil),
      call(user, "anything")
    ]

    expect(results.map(&:size)).to eq([0, 0, 0, 1])
  end

  it "matches title, description and identifier ignoring case" do
    user = create(:user)
    project = create(:issues_project, user:, key: "INFRA")
    by_title = create(:issue, user:, project:, title: "Disk FULL")
    by_description = create(
      :issue, user:, project:, title: "x", description: "the Disk is bad"
    )

    expect(call(user, "disk")).to match_array([by_title, by_description])
    expect(call(user, "IS BAD")).to eq([by_description])
    expect(call(user, "infra-#{by_title.number}")).to include(by_title)
  end

  it "searches every Project and hides closed and foreign Issues" do
    user = create(:user)
    infra = create(:issues_project, user:, key: "INFRA")
    home = create(:issues_project, user:, key: "HOME")
    open_infra = create(:issue, user:, project: infra, title: "Match one")
    open_home = create(:issue, user:, project: home, title: "Match two")
    create(:issue, user:, project: home, title: "Match done", status: :done)
    create(
      :issue, user:, project: home, title: "Match gone", status: :cancelled
    )
    create(:issue, title: "Match foreign")

    results = call(user, "match")

    expect(results).to match_array([open_infra, open_home])
  end

  it "puts the exact identifier first, then the newest Issues" do
    user = create(:user)
    infra = create(:issues_project, user:, key: "INFRA")
    home = create(:issues_project, user:, key: "HOME")
    exact = create(
      :issue, user:, project: infra, title: "Old", created_at: 3.days.ago
    )
    newer = create(
      :issue, user:, project: home, title: "infra-#{exact.number} notes",
      created_at: 1.day.ago
    )
    older = create(
      :issue, user:, project: home, title: "x",
      description: "see INFRA-#{exact.number}", created_at: 2.days.ago
    )

    results = call(user, "infra-#{exact.number}".downcase)

    expect(results).to eq([exact, newer, older])
  end

  it "breaks a created_at tie with the newest id first" do
    user = create(:user)
    project = create(:issues_project, user:)
    time = Time.zone.parse("2026-01-01 10:00")
    first = create(:issue, user:, project:, title: "Tie", created_at: time)
    second = create(:issue, user:, project:, title: "Tie", created_at: time)

    results = call(user, "tie")

    expect(results).to eq([second, first])
  end

  it "returns at most 8 Issues" do
    user = create(:user)
    project = create(:issues_project, user:)
    create_list(:issue, 9, user:, project:, title: "Lots")

    expect(call(user, "lots").size).to eq(8)
  end

  it "matches percent and underscore as literal text" do
    user = create(:user)
    project = create(:issues_project, user:)
    literal = create(:issue, user:, project:, title: "100%_off")
    create(:issue, user:, project:, title: "100 percent off")

    expect([call(user, "%_"), call(user, "0%_o")]).to eq(
      [[literal], [literal]]
    )
  end

  it "preloads only the Project of each Issue" do
    user = create(:user)
    create(:issue, user:, title: "Preload")

    issue = call(user, "preload").first

    expect(issue.association(:project)).to be_loaded
    expect(issue.association(:labels)).not_to be_loaded
    expect(issue.association(:parent)).not_to be_loaded
  end
end

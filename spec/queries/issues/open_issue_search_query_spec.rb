require "rails_helper"

RSpec.describe Issues::OpenIssueSearchQuery do
  def call(user, query)
    described_class.call(
      issues: IssuePolicy.scope_for(user),
      projects: Issues::ProjectPolicy.scope_for(user),
      query:
    ).to_a
  end

  it "lists open Issues for a blank query, nil or only spaces" do
    user = create(:user)
    older = create(:issue, user:, updated_at: 2.hours.ago)
    newer = create(:issue, user:, updated_at: 1.hour.ago)

    results = [call(user, ""), call(user, "   "), call(user, nil)]

    expect(results).to eq([[newer, older]] * 3)
  end

  it "lists Issues from every Project, whatever their open status" do
    user = create(:user)
    infra = create(:issues_project, user:, key: "INFRA")
    home = create(:issues_project, user:, key: "HOME")
    statuses = %i[backlog ready in_progress in_review]
    issues = statuses.each_with_index.map do |status, index|
      project = index.even? ? infra : home
      create(
        :issue, user:, project:, status:, updated_at: (index + 1).hours.ago
      )
    end

    expect(call(user, "")).to eq(issues)
  end

  it "breaks an updated_at tie with the newest id first" do
    user = create(:user)
    tie_time = 2.hours.ago
    oldest = create(:issue, user:, updated_at: 3.hours.ago)
    first = create(:issue, user:, updated_at: tie_time)
    second = create(:issue, user:, updated_at: tie_time)
    newest = create(:issue, user:, updated_at: 1.hour.ago)

    expect(call(user, "")).to eq([newest, second, first, oldest])
  end

  it "lists at most 8 open Issues and drops the oldest" do
    user = create(:user)
    create_list(:issue, 7, user:, updated_at: 1.day.ago)
    seven = call(user, "").size
    create(:issue, user:, updated_at: 1.day.ago)
    eight = call(user, "").size
    oldest = create(:issue, user:, updated_at: 5.days.ago)

    nine = call(user, "")

    expect([seven, eight, nine.size]).to eq([7, 8, 8])
    expect(nine).not_to include(oldest)
  end

  it "leaves out closed and foreign Issues however new" do
    user = create(:user)
    open = create(:issue, user:, updated_at: 1.day.ago)
    create(:issue, user:, status: :done, updated_at: 1.minute.ago)
    create(:issue, user:, status: :cancelled, updated_at: 1.minute.ago)
    create(:issue, updated_at: 1.minute.ago)

    expect(call(user, "")).to eq([open])
  end

  it "moves an Issue to the top after an edit, not after a Comment" do
    user = create(:user)
    old = create(:issue, user:, updated_at: 3.days.ago)
    mid = create(:issue, user:, updated_at: 2.days.ago)
    newer = create(:issue, user:, updated_at: 1.day.ago)
    create(:issues_comment, issue: old)
    create(:issues_activity_entry, issue: old)
    before = call(user, "")

    old.update!(title: "Edited")
    after_title = call(user, "")
    mid.update!(description: "Edited")
    after_description = call(user, "")
    newer.update!(status: :ready)
    after_status = call(user, "")

    expect(before).to eq([newer, mid, old])
    expect(after_title).to eq([old, newer, mid])
    expect(after_description).to eq([mid, old, newer])
    expect(after_status).to eq([newer, mid, old])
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

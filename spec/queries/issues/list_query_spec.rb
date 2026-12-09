require "rails_helper"

RSpec.describe Issues::ListQuery, ".call" do
  def call(user, project_key: nil, status: nil, all: false, search: nil)
    described_class.call(
      issues: Issue.where(user:),
      projects: Issues::Project.where(user:),
      project_key:, status:, all:, search:
    )
  end

  it "hides closed issues by default and shows them for all" do
    user = create(:user)
    project = create(:issues_project, user:)
    open = create(:issue, user:, project:, status: :ready)
    done = create(:issue, user:, project:, status: :done)
    cancelled = create(:issue, user:, project:, status: :cancelled)
    create(:issue, status: :ready)

    default = call(user)
    everything = call(user, all: true)

    expect(default).to contain_exactly(open)
    expect(everything).to contain_exactly(open, done, cancelled)
  end

  it "filters by one or several statuses and ignores all" do
    user = create(:user)
    project = create(:issues_project, user:)
    ready = create(:issue, user:, project:, status: :ready)
    review = create(:issue, user:, project:, status: :in_review)
    done = create(:issue, user:, project:, status: :done)
    create(:issue, user:, project:, status: :backlog)

    one = call(user, status: "done", all: true)
    two = call(user, status: "ready,in_review,ready")

    expect(one).to contain_exactly(done)
    expect(two).to contain_exactly(ready, review)
  end

  it "filters by project key in any letter case, in scope only" do
    user = create(:user)
    mine = create(:issue, user:, project_key: "InFra")
    create(:issue, user:, project_key: "OTHER")
    create(:issue, project_key: "InFra")

    found = %w[InFra INFRA infra].map { call(user, project_key: it).to_a }

    expect(found).to eql([[mine]] * 3)
  end

  it "raises for a project outside the scope or with no match" do
    user = create(:user)
    create(:issue, user:, project_key: "INFRA")
    create(:issue, project_key: "SECRET")

    found = call(user, project_key: "INFRA")

    expect(found.size).to eql(1)
    ["NOPE", "SECRET", ""].each do |key|
      expect { call(user, project_key: key) }.to raise_error(
        Issues::ProjectKeyQuery::UnknownProject, "Project not found"
      )
    end
  end

  it "raises for the first status field that is not an enum key" do
    user = create(:user)
    create(:issue, user:)
    list = "backlog, ready, in_progress, in_review, done, cancelled"

    messages = ["In Progress", "ready,", "", "ready,Done,x"].map do |value|
      call(user, status: value)
    rescue described_class::UnknownStatus => error
      error.message
    end

    expect(messages).to eql(
      ["In Progress", "", "", "Done"].map do
        "Unknown status \"#{it}\"; use one of #{list}"
      end
    )
  end

  it "keeps the status error apart from record-not-found" do
    expect(described_class::UnknownStatus.superclass).to eql(StandardError)
  end

  it "orders newest first, newer id first on a tie" do
    user = create(:user)
    project = create(:issues_project, user:)
    old = create(:issue, user:, project:, created_at: 2.days.ago)
    time = 1.day.ago
    first = create(:issue, user:, project:, created_at: time)
    second = create(:issue, user:, project:, created_at: time)

    ordered = call(user).to_a

    expect(ordered).to eql([second, first, old])
  end

  it "preloads the project and returns the description column" do
    user = create(:user)
    create(:issue, user:, description: "# x")

    issue = call(user).first

    expect(issue.association(:project)).to be_loaded
    expect(issue.description).to eq("# x")
  end

  it "searches title and description in any letter case" do
    user = create(:user)
    project = create(:issues_project, user:)
    by_title = create(:issue, user:, project:, title: "Fix Café menu")
    by_text = create(:issue, user:, project:, description: "the CAFÉ bug")
    create(:issue, user:, project:, title: "Other", description: "none")
    create(:issue, title: "Café elsewhere")

    lower = call(user, search: "café")
    upper = call(user, search: "CAFÉ")

    expect(lower).to contain_exactly(by_title, by_text)
    expect(upper).to contain_exactly(by_title, by_text)
  end

  it "searches the identifier as one joined string by substring" do
    user = create(:user)
    infra = create(:issues_project, user:, key: "infra")
    home = create(:issues_project, user:, key: "hp")
    create_list(:issue, 30, user:, project: infra)
    three = infra.issues.find_by!(number: 3)
    thirty = infra.issues.find_by!(number: 30)
    one = create(:issue, user:, project: home)

    exact = call(user, search: "INFRA-3")
    partial = call(user, search: "fra-3")
    lower_key = call(user, search: "HP-1")

    expect(exact).to contain_exactly(three, thirty)
    expect(partial).to contain_exactly(three, thirty)
    expect(lower_key).to contain_exactly(one)
  end

  it "never searches issues outside the scope" do
    user = create(:user)
    mine = create(:issue, user:, project_key: "INFRA", title: "Shared")
    create(:issue, project_key: "INFRA", title: "Shared")

    found = call(user, search: "shared")

    expect(found).to contain_exactly(mine)
  end

  it "returns no issues when the search matches nothing" do
    user = create(:user)
    create(:issue, user:, title: "Present")

    found = call(user, search: "absent")

    expect(found).to be_empty
  end

  it "combines the search with project, status and all" do
    user = create(:user)
    infra = create(:issues_project, user:, key: "INFRA")
    other = create(:issues_project, user:, key: "OTHER")
    open = create(:issue, user:, project: infra, title: "Zed", status: :ready)
    done = create(:issue, user:, project: infra, title: "Zed", status: :done)
    create(:issue, user:, project: infra, title: "Zed", status: :backlog)
    create(:issue, user:, project: other, title: "Zed", status: :ready)
    create(:issue, user:, project: infra, title: "Nope", status: :ready)

    default = call(user, search: "zed", project_key: "INFRA", status: "ready")
    closed = call(user, search: "zed", project_key: "INFRA", status: "done")
    everything = call(user, search: "zed", project_key: "INFRA", all: true)
    hidden = call(user, search: "zed", project_key: "INFRA")

    expect(default).to contain_exactly(open)
    expect(closed).to contain_exactly(done)
    expect(everything.size).to eql(3)
    expect(hidden).not_to include(done)
    expect(hidden.size).to eql(2)
  end

  it "ignores a nil, empty or blank search and strips the text" do
    user = create(:user)
    project = create(:issues_project, user:)
    older = create(
      :issue, user:, project:, title: "Alpha", created_at: 2.days.ago
    )
    newer = create(:issue, user:, project:, title: "Beta")
    all = [newer, older]

    unfiltered = [nil, "", "   "].map { call(user, search: it).to_a }
    padded = call(user, search: "  alpha ")

    expect(unfiltered).to eql([all] * 3)
    expect(padded).to contain_exactly(older)
  end

  it "adds no search clause for a blank search" do
    user = create(:user)

    blank = call(user, search: "  ").to_sql
    present = call(user, search: "x").to_sql

    expect(blank).not_to include("ILIKE")
    expect(present).to include("ILIKE")
  end

  it "matches a percent sign or underscore literally" do
    user = create(:user)
    project = create(:issues_project, user:)
    percent = create(:issue, user:, project:, title: "Save 50% now")
    create(:issue, user:, project:, title: "Save 500 now")
    underscore = create(:issue, user:, project:, title: "a_c")
    create(:issue, user:, project:, title: "abc")

    by_percent = call(user, search: "50%")
    by_underscore = call(user, search: "a_c")

    expect(by_percent).to contain_exactly(percent)
    expect(by_underscore).to contain_exactly(underscore)
  end

  it "orders search results like the list and keeps label order" do
    user = create(:user)
    project = create(:issues_project, user:)
    old = create(:issue, user:, project:, title: "Hit", created_at: 2.days.ago)
    time = 1.day.ago
    first = create(:issue, user:, project:, title: "Hit", created_at: time)
    second = create(:issue, user:, project:, title: "Hit", created_at: time)
    %w[c A b].each do |name|
      label = create(:issues_label, user:, name:)
      create(:issues_issue_label, issue: first, label:)
    end

    found = call(user, search: "hit").to_a

    expect(found).to eql([second, first, old])
    expect(found.second.labels.map(&:name)).to eql(%w[A b c])
  end
end

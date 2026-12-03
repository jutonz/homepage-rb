require "rails_helper"

RSpec.describe Issues::ListQuery, ".call" do
  def call(user, project_key: nil, status: nil, all: false)
    described_class.call(
      issues: Issue.where(user:),
      projects: Issues::Project.where(user:),
      project_key:, status:, all:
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
        described_class::UnknownProject, "Project not found"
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

  it "keeps the two errors apart from record-not-found" do
    expect(described_class::UnknownProject.ancestors).not_to include(
      ActiveRecord::RecordNotFound
    )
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

  it "preloads the project and the description" do
    user = create(:user)
    create(:issue, user:, description: "<div>x</div>")

    issue = call(user).first

    expect(issue.association(:project)).to be_loaded
    expect(issue.association(:rich_text_description)).to be_loaded
  end
end

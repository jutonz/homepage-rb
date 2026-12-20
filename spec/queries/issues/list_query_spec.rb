require "rails_helper"

RSpec.describe Issues::ListQuery, ".call" do
  def call(
    user, project_key: nil, status: nil, all: false, search: nil,
    label_names: nil
  )
    described_class.call(
      issues: Issue.where(user:),
      projects: Issues::Project.where(user:),
      labels: Issues::Label.where(user:),
      project_key:, status:, all:, search:, label_names:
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

  it "keeps only issues that carry every named label, once each" do
    user = create(:user)
    x, y, z = %w[X Y Z].map { create(:issues_label, user:, name: it) }
    both = create(:issue, user:, attached_labels: [x, y])
    all_three = create(:issue, user:, attached_labels: [x, y, z])
    create(:issue, user:, attached_labels: [x])
    create(:issue, user:, attached_labels: [y, z])
    create(:issue, user:)

    one = call(user, label_names: %w[X])
    two = call(user, label_names: %w[Y X]).to_a

    expect(one.size).to eql(3)
    expect(two).to contain_exactly(both, all_three)
    expect(two.map { it.labels.map(&:name) }).to contain_exactly(
      %w[X Y], %w[X Y Z]
    )
  end

  it "orders labelled issues newest first, newer id first on a tie" do
    user = create(:user)
    label = create(:issues_label, user:, name: "X")
    project = create(:issues_project, user:)
    time = 1.day.ago
    old = create(
      :issue, user:, project:, created_at: 3.days.ago,
      attached_labels: [label]
    )
    first = create(
      :issue, user:, project:, created_at: time, attached_labels: [label]
    )
    second = create(
      :issue, user:, project:, created_at: time, attached_labels: [label]
    )
    create(:issue, user:, project:, created_at: 2.days.ago)

    found = call(user, label_names: %w[X]).to_a

    expect(found).to eql([second, first, old])
  end

  it "combines the label with project, status, all and search" do
    user = create(:user)
    label = create(:issues_label, user:, name: "X")
    infra = create(:issues_project, user:, key: "INFRA")
    other = create(:issues_project, user:, key: "OTHER")
    hit = create(
      :issue, user:, project: infra, title: "Zed", status: :ready,
      attached_labels: [label]
    )
    done = create(
      :issue, user:, project: infra, title: "Zed", status: :done,
      attached_labels: [label]
    )
    create(
      :issue, user:, project: other, title: "Zed", attached_labels: [label]
    )
    create(:issue, user:, project: infra, title: "Zed")
    create(
      :issue, user:, project: infra, title: "Nope", attached_labels: [label]
    )
    names = %w[X]

    default = call(user, label_names: names)
    hidden = call(user, label_names: names, project_key: "infra")
    shown = call(user, label_names: names, all: true, project_key: "infra")
    status = call(user, label_names: names, status: "done")
    searched = call(
      user, label_names: names, search: "zed", all: true,
      project_key: "INFRA"
    )

    expect(default.size).to eql(3)
    expect(hidden).to contain_exactly(hit, default.find { it.title == "Nope" })
    expect(shown.size).to eql(3)
    expect(status).to contain_exactly(done)
    expect(searched).to contain_exactly(hit, done)
  end

  it "hides closed labelled issues unless a status list names them" do
    user = create(:user)
    label = create(:issues_label, user:, name: "X")
    ready = create(:issue, user:, status: :ready, attached_labels: [label])
    done = create(:issue, user:, status: :done, attached_labels: [label])
    create(:issue, user:, status: :cancelled, attached_labels: [label])
    create(:issue, user:, status: :done)

    default = call(user, label_names: %w[X])
    listed = call(user, label_names: %w[X], status: "ready,done")

    expect(default).to contain_exactly(ready)
    expect(listed).to contain_exactly(ready, done)
  end

  it "matches names in any letter case, ignoring surrounding spaces" do
    user = create(:user)
    label = create(:issues_label, user:, name: "bug")
    issue = create(:issue, user:, attached_labels: [label])
    create(:issue, user:)

    found = ["BUG", "  bug ", "  bUg ", "bug"].map do
      call(user, label_names: [it]).to_a
    end
    repeated = [%w[bug BUG], %w[bug bug], ["bug", "  bug "]].map do
      call(user, label_names: it).to_a
    end

    expect(found).to eql([[issue]] * 4)
    expect(repeated).to eql([[issue]] * 3)
  end

  it "reads a name with a comma as one label" do
    user = create(:user)
    a, b = %w[a b].map { create(:issues_label, user:, name: it) }
    comma = create(:issues_label, user:, name: "a, b")
    create(:issue, user:, attached_labels: [a, b])
    issue = create(:issue, user:, attached_labels: [comma])

    found = call(user, label_names: ["a, b"])

    expect(found).to contain_exactly(issue)
  end

  it "never lists issues of another user that carry a same-named label" do
    user = create(:user)
    mine = create(:issues_label, user:, name: "X")
    theirs = create(:issues_label, name: "X")
    issue = create(:issue, user:, attached_labels: [mine])
    create(:issue, user:)
    create(:issue, user: theirs.user, attached_labels: [theirs])

    found = call(user, label_names: %w[x])

    expect(found).to contain_exactly(issue)
  end

  it "lists every issue for an empty label array" do
    user = create(:user)
    label = create(:issues_label, user:, name: "X")
    with = create(:issue, user:, attached_labels: [label])
    without = create(:issue, user:)
    done = create(:issue, user:, status: :done)

    plain = call(user, label_names: [])
    everything = call(user, label_names: [], all: true)

    expect(plain).to contain_exactly(with, without)
    expect(everything).to contain_exactly(with, without, done)
  end

  it "raises one error that joins unknown label names in typed order" do
    user = create(:user)

    act = -> { call(user, label_names: %w[nope nah]).to_a }

    expect(&act).to raise_error(
      described_class::InvalidLabels,
      "Unknown Label: nope; Unknown Label: nah"
    )
  end

  it "raises the malformed error for a blank name" do
    user = create(:user)

    act = -> { call(user, label_names: [""]).to_a }

    expect(&act).to raise_error(
      described_class::InvalidLabels,
      "Labels must be an array of names"
    )
  end

  it "reports a bad status before bad labels" do
    user = create(:user)

    expect { call(user, status: "bogus", label_names: %w[nope]) }
      .to raise_error(described_class::UnknownStatus)
    expect { call(user, project_key: "NOPE", label_names: %w[nope]) }
      .to raise_error(Issues::ProjectKeyQuery::UnknownProject)
  end

  it "keeps the label error apart from record-not-found" do
    expect(described_class::InvalidLabels.superclass).to eql(StandardError)
  end
end

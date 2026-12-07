require "rails_helper"

# == Schema Information
#
# Table name: issues
# Database name: primary
#
#  id          :bigint           not null, primary key
#  description :text             default(""), not null
#  number      :integer          not null
#  position    :integer          not null
#  pr_url      :string
#  status      :enum             default("backlog"), not null
#  title       :string           not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#  project_id  :bigint           not null
#  user_id     :bigint           not null
#
# Indexes
#
#  index_issues_on_project_id             (project_id)
#  index_issues_on_project_id_and_number  (project_id,number) UNIQUE
#  index_issues_on_user_id                (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (project_id => issues_projects.id)
#  fk_rails_...  (user_id => users.id)
#
RSpec.describe Issue do
  it { is_expected.to belong_to(:user) }

  it do
    is_expected.to belong_to(:project).class_name("Issues::Project")
  end

  it do
    is_expected.to have_db_column(:description)
      .of_type(:text)
      .with_options(null: false, default: "")
  end

  it do
    is_expected.to normalize(:description)
      .from("a\r\nb\rc\nd")
      .to("a\nb\nc\nd")
  end

  it do
    is_expected.to have_many(:source_links)
      .class_name("Issues::Link")
      .with_foreign_key(:source_issue_id)
      .inverse_of(:source_issue)
      .dependent(:destroy)
  end

  it do
    is_expected.to have_many(:target_links)
      .class_name("Issues::Link")
      .with_foreign_key(:target_issue_id)
      .inverse_of(:target_issue)
      .dependent(:destroy)
  end
  it { is_expected.to validate_presence_of(:title) }
  it { is_expected.to validate_length_of(:title).is_at_most(255) }

  it do
    is_expected.to allow_value("http://github.com/o/r/pull/1").for(:pr_url)
  end

  it do
    is_expected.to allow_value("https://github.com/o/r/pull/1").for(:pr_url)
  end

  it do
    is_expected.not_to allow_value("github.com/o/r/pull/1").for(:pr_url)
  end

  it { is_expected.not_to allow_value("ftp://example.com/x").for(:pr_url) }
  it { is_expected.not_to allow_value("https://a b.com").for(:pr_url) }
  it { is_expected.not_to allow_value("https://").for(:pr_url) }
  it { is_expected.to normalize(:pr_url).from("   ").to(nil) }

  it do
    is_expected.to normalize(:pr_url)
      .from(" https://github.com/o/r/pull/1 \n")
      .to("https://github.com/o/r/pull/1")
  end

  it {
    is_expected.to define_enum_for(:status)
      .with_values(
        backlog: "Backlog",
        ready: "Ready",
        in_progress: "In Progress",
        in_review: "In Review",
        done: "Done",
        cancelled: "Cancelled"
      )
      .backed_by_column_of_type(:enum)
      .with_prefix(:status)
      .validating
  }

  it "starts a new issue in Backlog" do
    issue = build(:issue)

    expect(issue.status).to eq("backlog")
    expect(issue).to be_status_backlog
  end

  it "casts a label to its key" do
    issue = build(:issue, status: "In Progress")

    expect(issue.status).to eq("in_progress")
  end

  it "stores exactly the six labels in order in the database enum" do
    labels = Issue.connection.select_values(
      "SELECT unnest(enum_range(NULL::issue_status))::text"
    )

    expect(labels).to eq(Issue.statuses.values)
  end

  it "fills the status of a row inserted without one" do
    project = create(:issues_project)

    Issue.connection.execute(
      "INSERT INTO issues " \
      "(title, user_id, project_id, number, position, created_at, " \
      "updated_at) " \
      "VALUES ('Old', #{project.user_id}, #{project.id}, 1, 1, NOW(), NOW())"
    )

    expect(Issue.find_by!(title: "Old").status).to eq("backlog")
  end

  it "refuses a status outside the list in the database" do
    issue = create(:issue)

    expect {
      Issue.transaction(requires_new: true) do
        Issue.where(id: issue.id).update_all("status = 'bogus'")
      end
    }.to raise_error(ActiveRecord::StatementInvalid, /invalid input value/)
    expect(issue.reload.status).to eq("backlog")
  end

  it "refuses a nil status in the database" do
    issue = create(:issue)

    expect {
      Issue.transaction(requires_new: true) do
        Issue.where(id: issue.id).update_all(status: nil)
      end
    }.to raise_error(ActiveRecord::NotNullViolation)
    expect(issue.reload.status).to eq("backlog")
  end

  it do
    is_expected.to have_db_column(:number)
      .of_type(:integer)
      .with_options(null: false)
  end

  it { is_expected.to have_db_index(%i[project_id number]).unique }

  it do
    is_expected.to have_db_column(:position)
      .of_type(:integer)
      .with_options(null: false)
  end

  it "refuses a second issue with the same position in a project" do
    first = create(:issue)
    duplicate = build(
      :issue,
      user: first.user,
      project: first.project,
      number: first.number + 1,
      position: first.position
    )

    expect { duplicate.save!(validate: false) }.to raise_error(
      ActiveRecord::RecordNotUnique, /issues_project_id_position_unique/
    )
  end

  it "allows the same position in another project" do
    first = create(:issue)
    other = build(:issue, number: first.number, position: first.position)

    expect { other.save!(validate: false) }.not_to raise_error
    expect(other.reload.position).to eq(first.position)
  end

  it "refuses a second issue with the same number in a project" do
    first = create(:issue)
    duplicate = build(
      :issue,
      user: first.user,
      project: first.project,
      number: first.number,
      position: first.position - 1
    )

    expect { duplicate.save!(validate: false) }
      .to raise_error(ActiveRecord::RecordNotUnique, /project_id_and_number/)
  end

  it "allows the same number in another project" do
    first = create(:issue)
    other = build(:issue, number: first.number, position: first.position)

    expect { other.save!(validate: false) }.not_to raise_error
    expect(other.reload.number).to eq(first.number)
  end

  describe "#identifier" do
    it "keeps case and inner characters of the key" do
      project = build_stubbed(:issues_project, key: "In-fra x")
      issue = build_stubbed(:issue, project:, number: 12)

      expect(issue.identifier).to eq("In-fra x-12")
    end

    it "follows a key change and keeps the number" do
      issue = create(:issue)
      issue.project.update!(key: "OPS")

      expect(issue.identifier).to eq("OPS-#{issue.number}")
    end
  end

  describe "#branch_name" do
    it "keeps case and inner characters of the key" do
      project = build_stubbed(:issues_project, key: "In-fra x")
      issue = build_stubbed(:issue, project:, number: 12)

      expect(issue.branch_name).to eq("jutonz/In-fra x-12")
    end

    it "follows a key change and keeps the number" do
      issue = create(:issue)
      issue.project.update!(key: "OPS")

      expect(issue.branch_name).to eq("jutonz/OPS-#{issue.number}")
    end

    it "follows a move to another project" do
      user = create(:user)
      issue = create(:issue, user:)
      other = create(:issues_project, user:, key: "MOVED")
      issue.update!(project: other, number: 7)

      expect(issue.branch_name).to eq("jutonz/MOVED-7")
    end
  end

  describe "#save_with_number" do
    it "never reuses the number of a deleted issue" do
      user = create(:user)
      project = create(:issues_project, user:)
      create(:issue, user:, project:)
      newest = create(:issue, user:, project:)
      newest.destroy!

      issue = create(:issue, user:, project:)

      expect(issue.number).to eq(3)
      expect(project.reload.last_issue_number).to eq(3)
    end

    it "takes no number and returns false for an invalid new issue" do
      project = create(:issues_project)
      issue = build(:issue, user: project.user, project:, title: "")

      result = issue.save_with_number

      expect(result).to be(false)
      expect(issue.errors[:title]).to eq(["can't be blank"])
      expect(issue.number).to be_nil
      expect(project.reload.last_issue_number).to eq(0)
    end

    it "keeps the number when the project does not change" do
      issue = create(:issue)
      issue.title = "Renamed"

      result = issue.save_with_number

      expect(result).to be(true)
      expect(issue.reload.title).to eq("Renamed")
      expect(issue.number).to eq(1)
      expect(issue.project.reload.last_issue_number).to eq(1)
    end

    it "gives a new number when the issue moves back" do
      user = create(:user)
      source = create(:issues_project, user:)
      target = create(:issues_project, user:)
      issue = create(:issue, user:, project: source)
      issue.project = target
      issue.save_with_number
      issue.project = source

      issue.save_with_number

      expect(issue.reload.project).to eq(source)
      expect(issue.number).to eq(2)
      expect(source.reload.last_issue_number).to eq(2)
    end

    it "keeps the identifier and counters when a move is refused" do
      user = create(:user)
      issue = create(:issue, user:)
      source = issue.project
      theirs = create(:issues_project)
      issue.project = theirs

      result = issue.save_with_number

      expect(result).to be(false)
      expect(issue.errors[:project]).to eq(["must exist"])
      expect(issue.reload.number).to eq(1)
      expect(issue.identifier).to eq("#{source.key}-1")
      expect(source.reload.last_issue_number).to eq(1)
      expect(theirs.reload.last_issue_number).to eq(0)
    end

    it "puts a new issue at the top and keeps the others in order" do
      user = create(:user)
      project = create(:issues_project, user:)
      other = create(:issues_project, user:)
      first = create(:issue, user:, project:)
      second = create(:issue, user:, project:)
      bystander = create(:issue, user:, project: other)

      newest = create(:issue, user:, project:)

      expect(project.issues.order(:position)).to eq([newest, second, first])
      expect(newest.position).to eq(second.position - 1)
      expect(bystander.reload.position).to eq(0)
    end

    it "puts a moved issue at the top of the new project" do
      user = create(:user)
      source = create(:issues_project, user:)
      target = create(:issues_project, user:)
      kept = create(:issue, user:, project: source)
      moving = create(:issue, user:, project: source)
      resident = create(:issue, user:, project: target)
      later = create(:issue, user:, project: source)

      moving.project = target
      moving.save_with_number

      expect(target.issues.order(:position)).to eq([moving, resident])
      expect(moving.reload.position).to eq(resident.position - 1)
      expect(source.issues.order(:position)).to eq([later, kept])
    end

    it "keeps the source project orderable after an issue leaves it" do
      user = create(:user)
      source = create(:issues_project, user:)
      target = create(:issues_project, user:)
      kept = create(:issue, user:, project: source)
      moving = create(:issue, user:, project: source)
      later = create(:issue, user:, project: source)
      moving.project = target
      moving.save_with_number

      result = later.reload.reposition(target: kept, side: "after")

      expect(result).to be(true)
      expect(source.issues.order(:position)).to eq([kept, later])
    end

    it "keeps the position when only the status or title changes" do
      user = create(:user)
      project = create(:issues_project, user:)
      first = create(:issue, user:, project:)
      second = create(:issue, user:, project:)
      second.status = :done
      second.title = "Renamed"

      result = second.save_with_number

      expect(result).to be(true)
      expect(project.issues.order(:position)).to eq([second, first])
      expect(second.reload.position).to eq(first.position - 1)
    end

    it "takes no position and returns false when a move is refused" do
      user = create(:user)
      issue = create(:issue, user:)
      before_position = issue.position
      theirs = create(:issues_project)
      resident = create(:issue, user: theirs.user, project: theirs)
      issue.project = theirs

      result = issue.save_with_number

      expect(result).to be(false)
      expect(issue.reload.position).to eq(before_position)
      expect(resident.reload.position).to eq(0)
    end
  end

  it "has a valid factory" do
    issue = build(:issue)

    expect(issue).to be_valid
  end

  it "requires a project" do
    issue = build(:issue, project: nil)

    expect(issue).not_to be_valid
    expect(issue.errors.full_messages).to eq(["Project must exist"])
  end

  it "rejects a project of a different user" do
    project = build(:issues_project)
    issue = build(:issue, project:)

    expect(issue).not_to be_valid
    expect(issue.errors.full_messages).to eq(["Project must exist"])
  end

  it "allows a blank description" do
    issue = build(:issue, description: "")

    expect(issue).to be_valid
  end

  describe "#reposition" do
    def seed
      project = create(:issues_project, :with_issues, issues_count: 5)
      [project, project.issues.order(:position).to_a]
    end

    def order(project)
      project.issues.order(:position).to_a
    end

    def snapshot(project)
      project.issues.order(:position).pluck(:id, :position)
    end

    it "moves an issue up one place" do
      project, (a, b, c, d, e) = seed
      bystanders = [a, d, e].map(&:position)

      result = c.reposition(target: b, side: "before")

      expect(result).to be(true)
      expect(order(project)).to eq([a, c, b, d, e])
      expect([a, d, e].map { it.reload.position }).to eq(bystanders)
    end

    it "moves an issue down one place" do
      project, (a, b, c, d, e) = seed

      result = b.reposition(target: c, side: "after")

      expect(result).to be(true)
      expect(order(project)).to eq([a, c, b, d, e])
    end

    it "places the issue after a target above it" do
      project, (a, b, c, d, e) = seed

      d.reposition(target: a, side: "after")

      expect(order(project)).to eq([a, d, b, c, e])
    end

    it "places the issue before a target below it" do
      project, (a, b, c, d, e) = seed

      a.reposition(target: c, side: "before")

      expect(order(project)).to eq([b, a, c, d, e])
    end

    it "changes nothing when the issue is already in that place" do
      project, (_a, b, c) = seed
      before = snapshot(project)

      result = b.reposition(target: c, side: "before")

      expect(result).to be(true)
      expect(snapshot(project)).to eq(before)
    end

    it "works across a gap left by a deleted issue" do
      project, (a, b, c, d, e) = seed
      c.destroy!

      e.reload.reposition(target: a, side: "before")

      expect(order(project)).to eq([e, a, b, d])
      expect(project.issues.pluck(:position).uniq.size).to eq(4)
    end

    it "moves down across a gap left by a deleted issue" do
      project, (a, b, c, d, e) = seed
      c.destroy!

      a.reload.reposition(target: e, side: "after")

      expect(order(project)).to eq([b, d, e, a])
    end

    it "keeps positions unique after many random moves" do
      project, issues = seed
      random = Random.new(1)

      20.times do
        moving, target = issues.sample(2, random:)
        moving.reload.reposition(
          target:, side: %w[before after].sample(random:)
        )
      end

      positions = project.issues.pluck(:position)
      expect(positions.uniq.size).to eq(5)
    end

    it "never changes a status" do
      _project, (a, b) = seed
      b.update!(status: :done)

      a.reposition(target: b, side: "after")

      expect(a.reload.status).to eq("backlog")
      expect(b.reload.status).to eq("done")
    end

    it "sets the status with the move and leaves bystanders alone" do
      project, (a, b, c, d, e) = seed
      outside = [d, e].map(&:position)

      result = a.reposition(target: c, side: "after", status: "done")

      expect(result).to be(true)
      expect(a.reload.status).to eq("done")
      expect(order(project)).to eq([b, c, a, d, e])
      expect([b, d, e].map { it.reload.status }).to eq(%w[backlog] * 3)
      expect([d, e].map(&:position)).to eq(outside)
    end

    it "accepts a status that equals the current one" do
      project, (a, b, c) = seed

      result = a.reposition(target: c, side: "after", status: "backlog")

      expect(result).to be(true)
      expect(a.reload.status).to eq("backlog")
      expect(order(project).first(3)).to eq([b, c, a])
    end

    it "refuses an unknown status and changes nothing" do
      project, (a, b) = seed
      before = snapshot(project)

      result = a.reposition(target: b, side: "after", status: "bogus")

      expect(result).to be(false)
      expect(snapshot(project)).to eq(before)
      expect(a.reload.status).to eq("backlog")
    end

    it "moves an issue that is invalid for another reason when no status" do
      project, (a, b, c) = seed
      a.update_column(:title, "x" * 300)

      result = a.reload.reposition(target: c, side: "after")

      expect(result).to be(true)
      expect(order(project).first(3)).to eq([b, c, a])
    end

    it "rolls the shift back when the status cannot be saved" do
      project, (a, _b, c) = seed
      before = snapshot(project)
      issue = Issue.find(a.id)
      allow(issue).to receive(:save!).and_raise(ActiveRecord::RecordInvalid)

      expect {
        issue.reposition(target: c, side: "after", status: "done")
      }.to raise_error(ActiveRecord::RecordInvalid)

      expect(snapshot(project)).to eq(before)
      expect(a.reload.status).to eq("backlog")
    end

    it "refuses a side other than before or after" do
      project, (a, b) = seed
      before = snapshot(project)

      result = a.reposition(target: b, side: "beside")

      expect(result).to be(false)
      expect(snapshot(project)).to eq(before)
    end

    it "refuses the issue itself as target" do
      project, (a, *) = seed
      before = snapshot(project)

      result = a.reposition(target: a, side: "after")

      expect(result).to be(false)
      expect(snapshot(project)).to eq(before)
    end

    it "refuses a target in another project and keeps both orders" do
      project, (a, *) = seed
      other = create(:issues_project, user: project.user)
      target = create(:issue, user: project.user, project: other)
      before = Issue.order(:id).pluck(:id, :position)

      result = a.reposition(target:, side: "before")

      expect(result).to be(false)
      expect(Issue.order(:id).pluck(:id, :position)).to eq(before)
    end

    it "refuses a target that another request deleted after the lookup" do
      project, (a, b) = seed
      Issue.where(id: b.id).delete_all
      before = snapshot(project)

      result = a.reposition(target: b, side: "after")

      expect(result).to be(false)
      expect(snapshot(project)).to eq(before)
    end

    it "refuses a move of an issue that another request deleted" do
      project, (a, b) = seed
      Issue.where(id: a.id).delete_all
      before = snapshot(project)

      result = a.reposition(target: b, side: "after")

      expect(result).to be(false)
      expect(snapshot(project)).to eq(before)
    end

    it "reads positions again inside the lock" do
      project, (a, b, c, d, e) = seed
      stale_a = Issue.find(a.id)
      stale_c = Issue.find(c.id)
      b.reposition(target: a, side: "before")

      stale_a.reposition(target: stale_c, side: "after")

      expect(order(project)).to eq([b, c, a, d, e])
    end
  end
end

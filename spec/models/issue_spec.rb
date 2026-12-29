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
#  parent_id   :bigint
#  project_id  :bigint           not null
#  user_id     :bigint           not null
#
# Indexes
#
#  index_issues_on_parent_id              (parent_id)
#  index_issues_on_project_id             (project_id)
#  index_issues_on_project_id_and_id      (project_id,id) UNIQUE
#  index_issues_on_project_id_and_number  (project_id,number) UNIQUE
#  index_issues_on_user_id                (user_id)
#
# Foreign Keys
#
#  fk_issues_parent_same_project  ([project_id, parent_id] => issues[project_id, id])
#  fk_rails_...                   (parent_id => issues.id) ON DELETE => nullify
#  fk_rails_...                   (project_id => issues_projects.id)
#  fk_rails_...                   (user_id => users.id)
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

  it do
    is_expected.to have_many(:comments)
      .class_name("Issues::Comment")
      .inverse_of(:issue)
  end

  it do
    is_expected.to have_many(:activity_entries)
      .class_name("Issues::ActivityEntry")
      .inverse_of(:issue)
  end

  it do
    is_expected.to belong_to(:parent)
      .class_name("Issue")
      .optional
      .inverse_of(:sub_issues)
  end

  it do
    is_expected.to have_many(:sub_issues)
      .class_name("Issue")
      .with_foreign_key(:parent_id)
      .inverse_of(:parent)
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

  describe "#closed?" do
    it "is true for Done and Cancelled" do
      expect(build_stubbed(:issue, status: :done)).to be_closed
      expect(build_stubbed(:issue, status: :cancelled)).to be_closed
    end

    it "is false for every open status" do
      open = %i[backlog ready in_progress in_review]

      expect(open.map { build_stubbed(:issue, status: it).closed? })
        .to eq([false, false, false, false])
    end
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

  describe "#to_param" do
    it "gives the identifier of a saved issue" do
      project = create(:issues_project, key: "In-fra x")
      issue = create(:issue, user: project.user, project:)

      expect(issue.to_param).to eq("In-fra x-#{issue.number}")
    end

    it "gives nil for a new issue" do
      expect(build(:issue).to_param).to be_nil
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

    it "keeps the identifier and counters when a move is refused" do
      user = create(:user)
      issue = create(:issue, user:)
      source = issue.project
      theirs = create(:issues_project)
      issue.project = theirs

      result = issue.save_with_number

      expect(result).to be(false)
      expect(issue.errors[:project])
        .to eq(["must exist", "cannot be changed"])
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

    it "keeps the position when only an open status or the title changes" do
      user = create(:user)
      project = create(:issues_project, user:)
      first = create(:issue, user:, project:)
      second = create(:issue, user:, project:)
      second.status = :in_progress
      second.title = "Renamed"

      result = second.save_with_number

      expect(result).to be(true)
      expect(project.issues.order(:position)).to eq([second, first])
      expect(second.reload.position).to eq(first.position - 1)
    end

    it "puts an Issue that closes at the top of its Project" do
      user = create(:user)
      project = create(:issues_project, user:)
      other = create(:issues_project, user:)
      bystander = create(:issue, user:, project: other)
      closing, middle, top = create_list(:issue, 3, user:, project:)
      closing.status = :done
      closing.title = "Renamed"

      result = closing.save_with_number

      expect(result).to be(true)
      expect(project.issues.order(:position)).to eq([closing, top, middle])
      expect(closing.reload.position).to eq(top.position - 1)
      expect(closing.title).to eq("Renamed")
      expect(bystander.reload.position).to eq(0)
    end

    it "puts an Issue that goes from Done to Cancelled at the top" do
      user = create(:user)
      project = create(:issues_project, user:)
      moving = create(:issue, user:, project:, status: :done)
      top = create(:issue, user:, project:)
      moving.status = :cancelled

      moving.save_with_number

      expect(project.issues.order(:position)).to eq([moving, top])
    end

    it "keeps the number and the other Issues' positions when it closes" do
      user = create(:user)
      project = create(:issues_project, user:)
      moving, other = create_list(:issue, 2, user:, project:)
      number = moving.number
      other_position = other.position
      moving.status = :done

      moving.save_with_number

      expect(moving.reload.number).to eq(number)
      expect(other.reload.position).to eq(other_position)
    end

    it "puts an Issue first when one save closes it and changes its " \
      "Parent" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue, parent, top = create_list(:issue, 3, user:, project:)
      issue.parent = parent
      issue.status = :done

      result = issue.save_with_number

      expect(result).to be(true)
      expect(project.issues.order(:position)).to eq([issue, top, parent])
      expect(issue.reload).to have_attributes(
        status: "done", parent_id: parent.id
      )
    end

    it "keeps the position when an Issue reopens" do
      user = create(:user)
      project = create(:issues_project, user:)
      done = create(:issue, user:, project:, status: :done)
      create(:issue, user:, project:)
      position = done.position
      done.status = :backlog

      done.save_with_number

      expect(done.reload.position).to eq(position)
    end

    it "keeps the position when a closed Issue keeps its closed status" do
      user = create(:user)
      project = create(:issues_project, user:)
      done = create(:issue, user:, project:, status: :done)
      create(:issue, user:, project:)
      position = done.position
      done.title = "Renamed"

      done.save_with_number

      expect(done.reload.position).to eq(position)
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

    it "refuses a move to another project of the same user" do
      user = create(:user)
      issue = create(:issue, user:)
      source = issue.project
      other = create(:issues_project, user:)
      bystander = create(:issue, user:, project: other)
      issue.project = other

      result = issue.save_with_number

      expect(result).to be(false)
      expect(issue.errors.full_messages)
        .to eq(["Project cannot be changed"])
      expect(issue.reload.project).to eq(source)
      expect(issue.number).to eq(1)
      expect(issue.identifier).to eq("#{source.key}-1")
      expect(source.reload.last_issue_number).to eq(1)
      expect(other.reload.last_issue_number).to eq(1)
      expect(bystander.reload.number).to eq(1)
    end

    it "takes no Project lock when a persisted save leaves the parent alone" do
      issue = create(:issue)
      issue.title = "Renamed"

      statements = sql_during { issue.save_with_number }

      expect(issue.reload.title).to eq("Renamed")
      expect(statements.grep(/FOR UPDATE/)).to be_empty
    end

    it "takes the Project lock when a persisted save changes the parent" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:)
      child.parent = parent

      statements = sql_during { child.save_with_number }

      expect(child.reload.parent).to eq(parent)
      expect(statements.grep(/FOR UPDATE/)).not_to be_empty
    end

    it "runs no descendants query when the Issue has no parent" do
      issue = create(:issue)

      statements = sql_during { issue.valid? }

      expect(statements.grep(/WITH RECURSIVE/)).to be_empty
    end

    it "runs the descendants query when the Issue has a parent" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:)

      statements = sql_during { child.valid? }

      expect(statements.grep(/WITH RECURSIVE/)).not_to be_empty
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
    def seed(issues_count: 5)
      project = create(:issues_project, :with_issues, issues_count:)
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
      project, (_a, b, c) = seed(issues_count: 3)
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
      _project, (a, b) = seed(issues_count: 2)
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
      project, (a, b, c) = seed(issues_count: 3)

      result = a.reposition(target: c, side: "after", status: "backlog")

      expect(result).to be(true)
      expect(a.reload.status).to eq("backlog")
      expect(order(project).first(3)).to eq([b, c, a])
    end

    it "refuses an unknown status and changes nothing" do
      project, (a, b) = seed(issues_count: 2)
      before = snapshot(project)

      result = a.reposition(target: b, side: "after", status: "bogus")

      expect(result).to be(false)
      expect(snapshot(project)).to eq(before)
      expect(a.reload.status).to eq("backlog")
    end

    it "moves an issue that is invalid for another reason when no status" do
      project, (a, b, c) = seed(issues_count: 3)
      a.update_column(:title, "x" * 300)

      result = a.reload.reposition(target: c, side: "after")

      expect(result).to be(true)
      expect(order(project).first(3)).to eq([b, c, a])
    end

    it "rolls the shift back when the status cannot be saved" do
      project, (a, _b, c) = seed(issues_count: 3)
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
      project, (a, b) = seed(issues_count: 2)
      before = snapshot(project)

      result = a.reposition(target: b, side: "beside")

      expect(result).to be(false)
      expect(snapshot(project)).to eq(before)
    end

    it "refuses the issue itself as target" do
      project, (a, *) = seed(issues_count: 2)
      before = snapshot(project)

      result = a.reposition(target: a, side: "after")

      expect(result).to be(false)
      expect(snapshot(project)).to eq(before)
    end

    it "refuses a target in another project and keeps both orders" do
      project, (a, *) = seed(issues_count: 2)
      other = create(:issues_project, user: project.user)
      target = create(:issue, user: project.user, project: other)
      before = Issue.order(:id).pluck(:id, :position)

      result = a.reposition(target:, side: "before")

      expect(result).to be(false)
      expect(Issue.order(:id).pluck(:id, :position)).to eq(before)
    end

    it "refuses a target that another request deleted after the lookup" do
      project, (a, b) = seed(issues_count: 2)
      Issue.where(id: b.id).delete_all
      before = snapshot(project)

      result = a.reposition(target: b, side: "after")

      expect(result).to be(false)
      expect(snapshot(project)).to eq(before)
    end

    it "refuses a move of an issue that another request deleted" do
      project, (a, b) = seed(issues_count: 2)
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

  describe "#save_with_labels inside a caller's transaction" do
    it "keeps the old Labels when the save is invalid" do
      user = create(:user)
      issue = create(:issue, user:)
      old, fresh = create_pair(:issues_label, user:)
      issue.labels = [old]
      issue.title = ""

      saved = Issue.transaction { issue.save_with_labels([fresh]) }

      expect(saved).to be(false)
      expect(Issues::IssueLabel.where(issue:).pluck(:label_id)).to eq(
        [old.id]
      )
    end

    it "still commits the new Labels when the save is valid" do
      user = create(:user)
      issue = create(:issue, user:)
      label = create(:issues_label, user:)

      saved = Issue.transaction { issue.save_with_labels([label]) }

      expect(saved).to be(true)
      expect(Issues::IssueLabel.where(issue:).pluck(:label_id)).to eq(
        [label.id]
      )
    end
  end

  describe "parent" do
    def errors_for(issue)
      issue.valid?
      issue.errors[:parent]
    end

    it "accepts a parent in the same project" do
      parent = create(:issue)
      child = create(:issue, user: parent.user, project: parent.project)
      child.parent = parent
      number, position = child.number, child.position

      expect(child).to be_valid
      expect(child.save_with_number).to be(true)
      expect(child.reload.slice(:number, :position).values)
        .to eq([number, position])
      expect(child.reload.parent).to eq(parent)
      expect(parent.sub_issues).to eq([child])
    end

    it "refuses a parent in another project" do
      user = create(:user)
      child = create(:issue, user:)
      other = create(:issue, user:)
      child.parent = other

      expect(errors_for(child)).to eq(["must be in the same Project"])
      expect(child.save_with_number).to be(false)
      expect(child.reload.parent_id).to be_nil
    end

    it "refuses an issue as its own parent" do
      issue = create(:issue)
      issue.parent = issue

      expect(errors_for(issue)).to eq(
        ["cannot be this Issue or one of its Sub-issues"]
      )
    end

    it "refuses a parent that sits under the issue at any depth" do
      user = create(:user)
      project = create(:issues_project, user:)
      a = create(:issue, user:, project:)
      b = create(:issue, user:, project:, parent: a)
      c = create(:issue, user:, project:, parent: b)
      a.parent = c

      expect(errors_for(a)).to eq(
        ["cannot be this Issue or one of its Sub-issues"]
      )
      expect(a.save_with_number).to be(false)
      expect(a.reload.parent_id).to be_nil
    end

    it "accepts a grandparent as the parent" do
      user = create(:user)
      project = create(:issues_project, user:)
      a = create(:issue, user:, project:)
      b = create(:issue, user:, project:, parent: a)
      c = create(:issue, user:, project:, parent: b)

      c.parent = a

      expect(c).to be_valid
      expect(c.save_with_number).to be(true)
      expect(c.reload.parent).to eq(a)
    end

    it "accepts a sibling as the parent" do
      user = create(:user)
      project = create(:issues_project, user:)
      a = create(:issue, user:, project:)
      b = create(:issue, user:, project:, parent: a)
      sibling = create(:issue, user:, project:, parent: a)

      b.parent = sibling

      expect(b).to be_valid
      expect(b.save_with_number).to be(true)
      expect(b.reload.parent).to eq(sibling)
    end

    it "accepts an unrelated issue as the parent" do
      user = create(:user)
      project = create(:issues_project, user:)
      a = create(:issue, user:, project:)
      b = create(:issue, user:, project:, parent: a)
      loose = create(:issue, user:, project:)

      b.parent = loose

      expect(b).to be_valid
      expect(b.save_with_number).to be(true)
      expect(b.reload.parent).to eq(loose)
    end

    it "keeps the Sub-issues and clears their parent on delete" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:)
      bystander = create(:issue, user:, project:)

      parent.destroy!

      expect(child.reload.parent_id).to be_nil
      expect(Issue.exists?(child.id)).to be(true)
      expect(bystander.reload.parent_id).to be_nil
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "refuses a self parent in the database" do
      issue = create(:issue)

      expect {
        Issue.transaction(requires_new: true) do
          Issue.where(id: issue.id).update_all(parent_id: issue.id)
        end
      }.to raise_error(ActiveRecord::CheckViolation)
      expect(issue.reload.parent_id).to be_nil
    end

    it "refuses a parent in another project in the database" do
      user = create(:user)
      issue = create(:issue, user:)
      other = create(:issue, user:)

      expect {
        Issue.transaction(requires_new: true) do
          Issue.where(id: issue.id).update_all(parent_id: other.id)
        end
      }.to raise_error(ActiveRecord::InvalidForeignKey)
      expect(issue.reload.parent_id).to be_nil
    end

    it "allows a parent in the same project in the database" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:)
      other = create(:issue, user:, project:)

      Issue.where(id: issue.id).update_all(parent_id: other.id)

      expect(issue.reload.parent_id).to eq(other.id)
    end
  end

  describe "under concurrency" do
    self.use_transactional_tests = false

    def run_threads(count)
      threads = Array.new(count) do |index|
        Thread.new do
          ActiveRecord::Base.connection_pool.with_connection do
            yield(index)
          end
        end
      end
      threads.each(&:join)
    end

    it "keeps every position unique in a project" do
      ConcurrencyUser.purge
      user = create(:user, :concurrency)
      project = create(:issues_project, :with_issues, user:, issues_count: 5)
      seeded = project.issues.to_a

      begin
        run_threads(8) do |index|
          random = Random.new(index)
          10.times do
            moving, target = seeded.sample(2, random:)
            Issue.find(moving.id).reposition(
              target: Issue.find(target.id),
              side: %w[before after].sample(random:)
            )
          end
          own = Issues::Project.find(project.id)
          user.issues.new(title: "New #{index}", project: own).save_with_number
        end

        positions = Issue.where(project:).pluck(:position)
        expect(positions.size).to eq(13)
        expect(positions.uniq.size).to eq(13)
      ensure
        ConcurrencyUser.purge
      end
    end

    it "never lets two parent writes form a loop" do
      ConcurrencyUser.purge
      user = create(:user, :concurrency)
      project = create(:issues_project, user:)
      first = create(:issue, user:, project:)
      second = create(:issue, user:, project:)
      ready = Queue.new
      slow_validation = Module.new do
        def valid?(*)
          super.tap { sleep(0.2) }
        end
      end

      begin
        results = Array.new(2)
        run_threads(2) do |index|
          mine, other = index.zero? ? [first, second] : [second, first]
          issue = Issue.find(mine.id)
          issue.parent = Issue.find(other.id)
          issue.singleton_class.prepend(slow_validation)
          ready << index
          sleep(0.01) until ready.size == 2
          results[index] = issue.save_with_number
        end

        expect(results).to contain_exactly(true, false)
        parents = Issue.where(id: [first.id, second.id]).pluck(:parent_id)
        expect(parents.compact.size).to eq(1)
      ensure
        ConcurrencyUser.purge
      end
    end
  end
end

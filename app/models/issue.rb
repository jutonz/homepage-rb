# typed: strict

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
class Issue < ApplicationRecord
  BRANCH_PREFIX = "jutonz/"
  CLOSED_STATUSES = T.let(%w[done cancelled].freeze, T::Array[String])
  REPOSITION_SIDES = T.let(%w[before after].freeze, T::Array[String])

  belongs_to(:user)
  belongs_to(:project, class_name: "Issues::Project")
  belongs_to(
    :parent,
    class_name: "Issue",
    optional: true,
    inverse_of: :sub_issues
  )
  has_many(
    :sub_issues,
    class_name: "Issue",
    foreign_key: :parent_id,
    inverse_of: :parent
  )
  has_many(
    :source_links,
    class_name: "Issues::Link",
    foreign_key: :source_issue_id,
    inverse_of: :source_issue,
    dependent: :destroy
  )
  has_many(
    :target_links,
    class_name: "Issues::Link",
    foreign_key: :target_issue_id,
    inverse_of: :target_issue,
    dependent: :destroy
  )
  has_many(:issue_labels, class_name: "Issues::IssueLabel")
  has_many(:comments, class_name: "Issues::Comment", inverse_of: :issue)
  has_many(
    :activity_entries,
    class_name: "Issues::ActivityEntry",
    inverse_of: :issue
  )
  has_many(
    :labels,
    -> { merge(Issues::Label.in_name_order) },
    through: :issue_labels,
    class_name: "Issues::Label"
  )

  enum(
    :status,
    {
      backlog: "Backlog",
      ready: "Ready",
      in_progress: "In Progress",
      in_review: "In Review",
      done: "Done",
      cancelled: "Cancelled"
    },
    validate: true,
    prefix: true
  )

  validates(:title, presence: true, length: {maximum: 255})
  validates(:pr_url, http_url: true)
  normalizes(:pr_url, with: -> { it.strip.presence })
  normalizes(:description, with: -> { it.gsub(/\r\n?/, "\n") })
  validate(:project_belongs_to_user)
  validate(:project_unchanged, on: :update)
  validate(:parent_in_same_project)
  validate(:parent_outside_own_tree)

  IDENTIFIER_SQL = "CONCAT(issues_projects.key, '-', issues.number)"

  sig { returns(String) }
  def identifier
    "#{T.must(project).key}-#{number}"
  end

  sig { returns(T.nilable(String)) }
  def to_param
    identifier unless new_record?
  end

  sig { returns(T::Boolean) }
  def closed?
    CLOSED_STATUSES.include?(status)
  end

  sig { returns(String) }
  def branch_name
    "#{BRANCH_PREFIX}#{identifier}"
  end

  sig { returns(T::Boolean) }
  def save_with_number
    return false unless valid?
    return save! unless new_record? || parent_id_changed? || closing?

    issue_project = T.must(project)
    issue_project.with_lock do
      next false unless valid?

      self.number = issue_project.take_next_issue_number if new_record?
      self.position = issue_project.top_issue_position if put_on_top?
      save!
    end
  end

  sig { params(labels: T::Enumerable[Issues::Label]).returns(T::Boolean) }
  def save_with_labels(labels)
    # requires_new keeps the Rollback below effective when a caller wraps
    # this save in its own transaction.
    saved = transaction(requires_new: true) do
      self.labels = labels.to_a
      save_with_number.tap { raise(ActiveRecord::Rollback) unless it }
    end
    saved == true
  end

  sig do
    params(target: Issue, side: String, status: T.nilable(String))
      .returns(T::Boolean)
  end
  def reposition(target:, side:, status: nil)
    return false unless REPOSITION_SIDES.include?(side)
    return false if target.id == id || target.project_id != project_id
    return false unless status.nil? || assign_valid_status(status)

    T.must(project).with_lock do
      from = Issue.where(id:).pick(:position)
      to = Issue.where(id: target.id).pick(:position)
      next false if from.nil? || to.nil?

      shift_between(from, to, side == "before")
      save! unless status.nil?
      true
    end
  end

  private

  sig { returns(T::Boolean) }
  def closing?
    status_changed? && closed?
  end

  sig { returns(T::Boolean) }
  def put_on_top?
    new_record? || closing?
  end

  sig { params(status: String).returns(T::Boolean) }
  def assign_valid_status(status)
    self.status = status
    valid?
  end

  sig { params(from: Integer, to: Integer, before: T::Boolean).void }
  def shift_between(from, to, before)
    dest =
      if to < from # mutineer:disable-line comparison -- to never equals from
        before ? to : to + 1
      else
        before ? to - 1 : to
      end
    low, high, shift =
      if dest < from # mutineer:disable-line comparison -- one-row range
        [dest, from, 1]
      else
        [from, dest, -1]
      end
    Issue.where(project_id:, position: low..high).update_all([
      "position = CASE WHEN id = ? THEN ? ELSE position + ? END",
      id, dest, shift
    ])
  end

  sig { void }
  def project_unchanged
    errors.add(:project, "cannot be changed") if project_id_changed?
  end

  sig { void }
  def parent_in_same_project
    issue_parent = parent
    return if issue_parent.nil? || issue_parent.project_id == project_id

    errors.add(:parent, "must be in the same Project")
  end

  sig { void }
  def parent_outside_own_tree
    return if parent_id.nil?
    return unless Issues::DescendantsQuery.call(issue: self)
      .exists?(id: parent_id)

    errors.add(:parent, "cannot be this Issue or one of its Sub-issues")
  end

  sig { void }
  def project_belongs_to_user
    issue_project = project
    return if issue_project.nil? || issue_project.user == user

    errors.add(:project, :required)
  end
end

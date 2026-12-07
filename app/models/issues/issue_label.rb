# typed: strict

# == Schema Information
#
# Table name: issues_issue_labels
# Database name: primary
#
#  id         :bigint           not null, primary key
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  issue_id   :bigint           not null
#  label_id   :bigint           not null
#
# Indexes
#
#  index_issues_issue_labels_on_issue_id_and_label_id  (issue_id,label_id) UNIQUE
#  index_issues_issue_labels_on_label_id               (label_id)
#
# Foreign Keys
#
#  fk_rails_...  (issue_id => issues.id) ON DELETE => cascade
#  fk_rails_...  (label_id => issues_labels.id) ON DELETE => cascade
#
module Issues
  class IssueLabel < ApplicationRecord
    belongs_to(:issue)
    belongs_to(:label, class_name: "Issues::Label")

    validates(:label, uniqueness: {scope: :issue_id})
    validate(:label_shares_issue_user)

    private

    sig { void }
    def label_shares_issue_user
      issue_record = issue
      label_record = label
      return if issue_record.nil? || label_record.nil?
      return if issue_record.user_id == label_record.user_id

      errors.add(:label, "must belong to the same user")
    end
  end
end

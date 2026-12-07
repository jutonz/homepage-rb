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
FactoryBot.define do
  factory :issues_issue_label, class: "Issues::IssueLabel" do
    issue
    label { association(:issues_label, user: issue.user) }
  end
end

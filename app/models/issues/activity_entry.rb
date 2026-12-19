# typed: strict

# == Schema Information
#
# Table name: issues_activity_entries
# Database name: primary
#
#  id                     :bigint           not null, primary key
#  api_token_name         :string
#  from_value             :string
#  kind                   :enum             not null
#  link_reading           :string
#  other_issue_identifier :string
#  to_value               :string
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#  issue_id               :bigint           not null
#  other_issue_id         :bigint
#
# Indexes
#
#  index_issues_activity_entries_on_issue_id        (issue_id)
#  index_issues_activity_entries_on_other_issue_id  (other_issue_id)
#
# Foreign Keys
#
#  fk_rails_...  (issue_id => issues.id) ON DELETE => cascade
#  fk_rails_...  (other_issue_id => issues.id) ON DELETE => nullify
#
module Issues
  class ActivityEntry < ApplicationRecord
    belongs_to(:issue)
    belongs_to(:other_issue, class_name: "Issue", optional: true)

    enum(
      :kind,
      {
        status_changed: "status_changed",
        pr_url_changed: "pr_url_changed",
        link_added: "link_added",
        link_removed: "link_removed",
        parent_changed: "parent_changed",
        created: "created"
      },
      validate: true,
      prefix: true
    )
  end
end

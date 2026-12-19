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
FactoryBot.define do
  factory :issues_activity_entry, class: "Issues::ActivityEntry" do
    issue
    kind { :status_changed }
    from_value { "Backlog" }
    to_value { "Ready" }

    trait(:created) do
      kind { :created }
      from_value { nil }
      to_value { nil }
    end

    trait(:pr_url_changed) do
      kind { :pr_url_changed }
      from_value { nil }
      to_value { "https://github.com/o/r/pull/1" }
    end

    trait(:parent_changed) do
      kind { :parent_changed }
      from_value { nil }
      to_value { "WEB-3" }
    end

    trait(:link_added) do
      kind { :link_added }
      from_value { nil }
      to_value { nil }
      link_reading { "Blocks" }
      other_issue factory: :issue
      other_issue_identifier { other_issue.identifier }
    end

    trait(:link_removed) do
      link_added
      kind { :link_removed }
    end
  end
end

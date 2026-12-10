# == Schema Information
#
# Table name: issues_links
# Database name: primary
#
#  id              :bigint           not null, primary key
#  link_type       :enum             not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  source_issue_id :bigint           not null
#  target_issue_id :bigint           not null
#
# Indexes
#
#  index_issues_links_on_pair_and_link_type  (LEAST(source_issue_id, target_issue_id), GREATEST(source_issue_id, target_issue_id), link_type) UNIQUE
#  index_issues_links_on_source_issue_id     (source_issue_id)
#  index_issues_links_on_target_issue_id     (target_issue_id)
#
# Foreign Keys
#
#  fk_rails_...  (source_issue_id => issues.id) ON DELETE => cascade
#  fk_rails_...  (target_issue_id => issues.id) ON DELETE => cascade
#
FactoryBot.define do
  factory :issues_link, class: "Issues::Link" do
    source_issue factory: :issue
    target_issue { association(:issue, user: source_issue.user) }
    link_type { :blocks }

    trait(:related) { link_type { :related } }
    trait(:duplicate) { link_type { :duplicate } }
  end
end

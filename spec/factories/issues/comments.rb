# == Schema Information
#
# Table name: issues_comments
# Database name: primary
#
#  id             :bigint           not null, primary key
#  api_token_name :string
#  body           :text             not null
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  issue_id       :bigint           not null
#
# Indexes
#
#  index_issues_comments_on_issue_id  (issue_id)
#
# Foreign Keys
#
#  fk_rails_...  (issue_id => issues.id) ON DELETE => cascade
#
FactoryBot.define do
  factory :issues_comment, class: "Issues::Comment" do
    issue
    sequence(:body) { "Comment #{it}" }
  end
end

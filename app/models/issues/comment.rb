# typed: strict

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
module Issues
  class Comment < ApplicationRecord
    belongs_to(:issue)

    validates(:body, presence: true, length: {maximum: 10_000})
    normalizes(:body, with: -> { it.gsub(/\r\n?/, "\n") })

    sig { returns(T::Boolean) }
    def edited?
      updated_at > created_at
    end
  end
end

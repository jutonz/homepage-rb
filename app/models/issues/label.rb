# typed: strict

# == Schema Information
#
# Table name: issues_labels
# Database name: primary
#
#  id         :bigint           not null, primary key
#  color      :enum             default("gray"), not null
#  name       :string           not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  user_id    :bigint           not null
#
# Indexes
#
#  index_issues_labels_on_user_id_and_lower_name  (user_id, lower((name)::text)) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (user_id => users.id)
#
module Issues
  class Label < ApplicationRecord
    belongs_to(:user)
    has_many(
      :issue_labels,
      class_name: "Issues::IssueLabel",
      foreign_key: :label_id,
      dependent: :destroy
    )

    enum(
      :color,
      %w[
        gray red orange amber yellow lime green emerald teal cyan sky blue
        indigo violet purple fuchsia pink rose
      ].index_by(&:itself),
      validate: {message: "Choose a valid color."},
      prefix: true
    )

    normalizes(:name, with: ->(value) { value.strip })

    validates(
      :name,
      presence: true,
      length: {maximum: 50},
      uniqueness: {scope: :user_id, case_sensitive: false}
    )

    scope(
      :in_name_order,
      -> { order(Arel.sql("lower(issues_labels.name)")) }
    )
  end
end

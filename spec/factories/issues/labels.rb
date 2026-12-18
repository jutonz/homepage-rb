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
FactoryBot.define do
  factory :issues_label, class: "Issues::Label" do
    user
    sequence(:name) { "Label #{it}" }
  end
end

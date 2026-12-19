# == Schema Information
#
# Table name: issues_projects
# Database name: primary
#
#  id                :bigint           not null, primary key
#  key               :string           not null
#  last_issue_number :integer          default(0), not null
#  name              :string           not null
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  user_id           :bigint           not null
#
# Indexes
#
#  index_issues_projects_on_user_id_and_lower_key   (user_id, lower((key)::text)) UNIQUE
#  index_issues_projects_on_user_id_and_lower_name  (user_id, lower((name)::text)) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (user_id => users.id)
#
FactoryBot.define do
  factory :issues_project, class: "Issues::Project" do
    user
    sequence(:name) { "Project #{it}" }
    sequence(:key) { "P#{it}" }

    trait(:web) { key { "WEB" } }
    trait(:infra) { key { "INFRA" } }

    trait(:long_board) do
      transient { backlog_count { 20 } }

      after(:create) do |project, evaluator|
        user = project.user
        evaluator.backlog_count.times do |index|
          create(
            :issue, user:, project:, status: :backlog, title: "L#{index}"
          )
        end
        create(:issue, user:, project:, title: "S", status: :ready)
      end
    end

    trait(:copy_board) do
      after(:create) do |project|
        user = project.user
        first = create(
          :issue, user:, project:, title: "A", status: :ready
        )
        create(:issue, user:, project:, title: "B", status: :ready)
        third = create(
          :issue, user:, project:, title: "C", status: :in_progress
        )
        create(:issues_link, source_issue: third, target_issue: first)
        create(:issue, user:, project:, title: "Sub", parent: first)
      end
    end

    trait(:with_issues) do
      transient { issues_count { 2 } }

      after(:create) do |project, evaluator|
        create_list(
          :issue, evaluator.issues_count, user: project.user, project:
        )
      end
    end
  end
end

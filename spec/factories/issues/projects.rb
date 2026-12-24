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
        rows = Array.new(evaluator.backlog_count) do
          {title: "L#{it}", status: "backlog"}
        end
        rows << {title: "S", status: "ready"}
        Issue.insert_all!(
          rows.each_with_index.map do |row, index|
            row.merge(
              user_id: project.user_id,
              project_id: project.id,
              number: index + 1,
              position: -index
            )
          end
        )
        project.update_columns(last_issue_number: rows.size)
      end
    end

    trait(:copy_board) do
      after(:create) do |project|
        user = project.user
        create(:issue, user:, project:, title: "A", status: :ready)
        create(:issue, user:, project:, title: "B", status: :ready)
        create(:issue, user:, project:, title: "C", status: :in_progress)
      end
    end

    trait(:copy_board_relations) do
      after(:create) do |project|
        first = project.issues.find_by!(title: "A")
        third = project.issues.find_by!(title: "C")
        create(:issues_link, source_issue: third, target_issue: first)
        create(
          :issue, user: project.user, project:, title: "Sub", parent: first
        )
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

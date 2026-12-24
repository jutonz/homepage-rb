# == Schema Information
#
# Table name: issues
# Database name: primary
#
#  id          :bigint           not null, primary key
#  description :text             default(""), not null
#  number      :integer          not null
#  position    :integer          not null
#  pr_url      :string
#  status      :enum             default("backlog"), not null
#  title       :string           not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#  parent_id   :bigint
#  project_id  :bigint           not null
#  user_id     :bigint           not null
#
# Indexes
#
#  index_issues_on_parent_id              (parent_id)
#  index_issues_on_project_id             (project_id)
#  index_issues_on_project_id_and_id      (project_id,id) UNIQUE
#  index_issues_on_project_id_and_number  (project_id,number) UNIQUE
#  index_issues_on_user_id                (user_id)
#
# Foreign Keys
#
#  fk_issues_parent_same_project  ([project_id, parent_id] => issues[project_id, id])
#  fk_rails_...                   (parent_id => issues.id) ON DELETE => nullify
#  fk_rails_...                   (project_id => issues_projects.id)
#  fk_rails_...                   (user_id => users.id)
#
FactoryBot.define do
  factory :issue do
    transient do
      project_key { nil }
      attached_labels { [] }
    end

    user
    project do
      association(:issues_project, user:, **{key: project_key}.compact)
    end
    sequence(:title) { "Issue #{it}" }
    sequence(:position)

    to_create do |issue|
      issue.save_with_number || raise(ActiveRecord::RecordInvalid, issue)
    end

    after(:create) do |issue, evaluator|
      evaluator.attached_labels.each do |label|
        create(:issues_issue_label, issue:, label:)
      end
    end

    trait(:sibling_of) do
      transient do
        sibling { nil }
      end

      user { sibling.user }
      project { sibling.project }
    end

    trait(:with_long_description) do
      description { "x\n\n" * 300 }
    end

    trait(:with_pr_url) { pr_url { "https://github.com/o/r/pull/1" } }

    trait(:detached) do
      user { nil }
      project { association(:issues_project, strategy: :build_stubbed) }
    end

    trait(:with_label) do
      after(:create) do |issue|
        label = create(:issues_label, user: issue.user, name: "Bug")
        create(:issues_issue_label, issue:, label:)
      end
    end

    trait(:with_labels) do
      after(:create) do |issue|
        %w[Bug Chore].each do |name|
          label = create(:issues_label, user: issue.user, name:)
          create(:issues_issue_label, issue:, label:)
        end
      end
    end

    trait(:with_blockers) do
      after(:create) do |issue|
        %w[Alpha Beta Gamma].each do |title|
          blocker = create(
            :issue, user: issue.user, project: issue.project, title:
          )
          create(:issues_link, source_issue: blocker, target_issue: issue)
        end
      end
    end

    trait(:with_sub_issues) do
      after(:create) do |issue|
        %w[First Second Third].each do |title|
          create(
            :issue, user: issue.user, project: issue.project,
            parent: issue, title:
          )
        end
      end
    end

    trait(:with_unattached_labels) do
      after(:create) do |issue|
        %w[Bug Chore Docs].each do |name|
          create(:issues_label, user: issue.user, name:)
        end
      end
    end
  end
end

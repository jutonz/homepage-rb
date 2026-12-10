FactoryBot.define do
  factory :issues_link_result, class: "Issues::LinksQuery::Result" do
    type { "blocks" }
    other_issue factory: :issue
    link { association(:issues_link, target_issue: other_issue) }

    trait(:blocked_by) { type { "blocked_by" } }
    trait(:related) { type { "related" } }
    trait(:duplicate_of) { type { "duplicate_of" } }
    trait(:duplicated_by) { type { "duplicated_by" } }

    skip_create
    initialize_with { new(link:, type:, other_issue:) }
  end
end

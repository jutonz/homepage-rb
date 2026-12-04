class CreateIssuesLinks < ActiveRecord::Migration[8.1]
  def change
    create_enum(:issue_link_type, %w[Blocks Related])

    create_table(:issues_links) do |t|
      t.references(
        :source_issue,
        null: false,
        foreign_key: {to_table: :issues, on_delete: :cascade}
      )
      t.references(
        :target_issue,
        null: false,
        foreign_key: {to_table: :issues, on_delete: :cascade}
      )
      t.enum(:link_type, enum_type: :issue_link_type, null: false)
      t.timestamps
    end

    add_index(
      :issues_links,
      "LEAST(source_issue_id, target_issue_id), " \
        "GREATEST(source_issue_id, target_issue_id), link_type",
      unique: true,
      name: "index_issues_links_on_pair_and_link_type"
    )
  end
end

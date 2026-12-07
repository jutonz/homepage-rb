class CreateIssuesLabels < ActiveRecord::Migration[8.1]
  def change
    create_table(:issues_labels) do |t|
      t.references(:user, null: false, foreign_key: true, index: false)
      t.string(:name, null: false)
      t.timestamps
    end

    add_index(
      :issues_labels,
      "user_id, lower(name)",
      unique: true,
      name: "index_issues_labels_on_user_id_and_lower_name"
    )

    create_table(:issues_issue_labels) do |t|
      t.references(
        :issue,
        null: false,
        foreign_key: {on_delete: :cascade},
        index: false
      )
      t.references(
        :label,
        null: false,
        foreign_key: {to_table: :issues_labels, on_delete: :cascade}
      )
      t.timestamps
    end

    add_index(:issues_issue_labels, %i[issue_id label_id], unique: true)
  end
end

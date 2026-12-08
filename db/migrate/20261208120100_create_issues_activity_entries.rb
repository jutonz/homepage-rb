class CreateIssuesActivityEntries < ActiveRecord::Migration[8.1]
  def change
    create_enum(
      :issue_activity_kind,
      %w[status_changed pr_url_changed link_added link_removed]
    )

    create_table(:issues_activity_entries) do |t|
      t.references(
        :issue,
        null: false,
        foreign_key: {on_delete: :cascade}
      )
      t.enum(:kind, enum_type: :issue_activity_kind, null: false)
      t.string(:from_value)
      t.string(:to_value)
      t.string(:link_reading)
      t.references(
        :other_issue,
        foreign_key: {to_table: :issues, on_delete: :nullify}
      )
      t.string(:other_issue_identifier)
      t.string(:api_token_name)
      t.timestamps
    end
  end
end

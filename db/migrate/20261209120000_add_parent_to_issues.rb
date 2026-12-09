class AddParentToIssues < ActiveRecord::Migration[8.1]
  def up
    add_reference(
      :issues, :parent,
      foreign_key: {to_table: :issues, on_delete: :nullify}
    )
    add_index(:issues, [:project_id, :id], unique: true)
    add_foreign_key(
      :issues, :issues,
      column: [:project_id, :parent_id],
      primary_key: [:project_id, :id],
      name: "fk_issues_parent_same_project"
    )
    add_check_constraint(
      :issues, "parent_id <> id", name: "issues_parent_not_self"
    )
    add_enum_value(:issue_activity_kind, "parent_changed")
  end

  def down
    raise(ActiveRecord::IrreversibleMigration)
  end
end

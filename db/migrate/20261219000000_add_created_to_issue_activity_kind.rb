class AddCreatedToIssueActivityKind < ActiveRecord::Migration[8.1]
  def up
    add_enum_value(:issue_activity_kind, "created")
  end

  def down
    raise(ActiveRecord::IrreversibleMigration)
  end
end

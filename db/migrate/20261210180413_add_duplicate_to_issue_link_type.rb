class AddDuplicateToIssueLinkType < ActiveRecord::Migration[8.1]
  def up
    add_enum_value(:issue_link_type, "Duplicate")
  end

  def down
    raise(ActiveRecord::IrreversibleMigration)
  end
end

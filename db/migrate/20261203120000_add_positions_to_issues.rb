class AddPositionsToIssues < ActiveRecord::Migration[8.1]
  def up
    add_column(:issues, :position, :integer)

    execute(<<~SQL)
      UPDATE issues
      SET position = ordered.position
      FROM (
        SELECT
          id,
          ROW_NUMBER() OVER (
            PARTITION BY project_id ORDER BY created_at DESC, id DESC
          ) AS position
        FROM issues
      ) AS ordered
      WHERE issues.id = ordered.id
    SQL

    change_column_null(:issues, :position, false)
    # A plain unique index fails the one-statement shift that a reorder runs.
    add_unique_constraint(
      :issues,
      %i[project_id position],
      deferrable: :immediate,
      name: "issues_project_id_position_unique"
    )
  end

  def down
    remove_column(:issues, :position)
  end
end

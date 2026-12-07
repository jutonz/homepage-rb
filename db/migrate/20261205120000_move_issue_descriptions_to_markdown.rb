class MoveIssueDescriptionsToMarkdown < ActiveRecord::Migration[8.1]
  def up
    add_column(:issues, :description, :text, null: false, default: "")

    rich_texts = ActionText::RichText.where(record_type: "Issue")
    rich_texts.find_each do |rich_text|
      execute(
        "UPDATE issues SET description = " \
        "#{connection.quote(rich_text.to_plain_text)} " \
        "WHERE id = #{rich_text.record_id.to_i}"
      )
    end

    execute(<<~SQL)
      DELETE FROM active_storage_attachments
      WHERE record_type = 'ActionText::RichText'
        AND record_id IN (
          SELECT id FROM action_text_rich_texts WHERE record_type = 'Issue'
        )
    SQL
    execute("DELETE FROM action_text_rich_texts WHERE record_type = 'Issue'")
  end

  def down
    raise(ActiveRecord::IrreversibleMigration)
  end
end

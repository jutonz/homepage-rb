class CreateIssuesComments < ActiveRecord::Migration[8.1]
  def change
    create_table(:issues_comments) do |t|
      t.references(
        :issue,
        null: false,
        foreign_key: {on_delete: :cascade}
      )
      t.text(:body, null: false)
      t.string(:api_token_name)
      t.timestamps
    end
  end
end

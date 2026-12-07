require "rails_helper"
require Rails.root.join(
  "db/migrate/20261205120000_move_issue_descriptions_to_markdown"
)

RSpec.describe MoveIssueDescriptionsToMarkdown do
  after { Issue.reset_column_information }

  def connection
    ActiveRecord::Base.connection
  end

  def migrate(direction)
    ActiveRecord::Migration.suppress_messages do
      described_class.new.public_send(direction)
    end
    Issue.reset_column_information
  end

  def drop_description_column
    connection.remove_column(:issues, :description)
    Issue.reset_column_information
  end

  def count(table, where = "TRUE")
    connection.select_value("SELECT COUNT(*) FROM #{table} WHERE #{where}")
  end

  def description_of(issue)
    connection.select_value(
      "SELECT description FROM issues WHERE id = #{issue.id}"
    )
  end

  def description_column
    connection.columns(:issues).find { it.name == "description" }
  end

  it "copies each description as plain text and tells blank from none" do
    issue = create(:issue)
    blank = create(:issue)
    blob = create(:active_storage_blob, filename: "notes.txt")
    drop_description_column
    rich_text = create(
      :action_text_rich_text,
      record_id: issue.id,
      attachment: blob
    )
    create(:active_storage_attachment, record_id: rich_text.id, blob:)

    migrate(:up)

    text = description_of(issue)
    expect(text).to include("Head")
    expect(text).to include("Hello bold a < b & c")
    expect(text).to include("[notes.txt]")
    expect(text).not_to match(/<[a-z\/]/)
    expect(description_of(blank)).to eq("")
  end

  it "deletes Issue rich texts and keeps the bystander rows" do
    issue = create(:issue)
    blob = create(:active_storage_blob, filename: "notes.txt")
    other = create(:active_storage_blob, filename: "other.txt")
    drop_description_column
    issue_rich = create(
      :action_text_rich_text,
      record_id: issue.id,
      attachment: blob
    )
    create(:active_storage_attachment, record_id: issue_rich.id, blob:)
    %w[Plant PlantImage Recipe].each do |type|
      rich = create(
        :action_text_rich_text,
        record_type: type,
        body: "<div>#{type}</div>"
      )
      create(:active_storage_attachment, record_id: rich.id, blob: other)
    end

    migrate(:up)

    expect(description_of(issue)).to include("Head")
    expect(count(:action_text_rich_texts, "record_type = 'Issue'")).to eq(0)
    expect(count(:action_text_rich_texts)).to eq(3)
    expect(count(:active_storage_attachments)).to eq(3)
    expect(count(:active_storage_blobs, "id = #{blob.id}")).to eq(1)
    expect(
      connection.select_values(
        "SELECT body FROM action_text_rich_texts ORDER BY record_type"
      )
    ).to eq(%w[Plant PlantImage Recipe].map { "<div>#{it}</div>" })
  end

  it "copies only Issue rich texts into the Issue with that id" do
    issue = create(:issue)
    drop_description_column
    create(
      :action_text_rich_text,
      record_id: issue.id,
      body: "<div>Mine</div>"
    )
    create(
      :action_text_rich_text,
      record_type: "Plants::Plant",
      record_id: issue.id,
      body: "<div>Plant</div>"
    )

    migrate(:up)

    expect(description_of(issue)).to eq("Mine")
  end

  it "keeps an attachment of another type that shares the rich-text id" do
    issue = create(:issue)
    drop_description_column
    rich_text = create(:action_text_rich_text, record_id: issue.id)
    create(
      :active_storage_attachment,
      name: "image",
      record_type: "Plants::PlantImage",
      record_id: rich_text.id
    )

    migrate(:up)

    expect(
      count(:active_storage_attachments, "record_type = 'Plants::PlantImage'")
    ).to eq(1)
  end

  it "adds a non-null text column that defaults to an empty string" do
    drop_description_column

    migrate(:up)

    expect(description_column.type).to eq(:text)
    expect(description_column.null).to be(false)
    expect(description_column.default).to eq("")
  end

  it "refuses a rollback and changes nothing" do
    issue = create(:issue, description: "Keep")

    expect { migrate(:down) }
      .to raise_error(ActiveRecord::IrreversibleMigration)

    expect(description_column).to be_present
    expect(description_of(issue)).to eq("Keep")
  end
end

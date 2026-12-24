require "rails_helper"
require Rails.root.join("db/migrate/20261218120000_add_color_to_issues_labels")
require Rails.root.join(
  "db/migrate/20261224120000_add_more_colors_to_label_color"
)

RSpec.describe AddMoreColorsToLabelColor do
  after do
    Issues::Label.reset_column_information
  end

  def migrate(migration, direction)
    ActiveRecord::Migration.suppress_messages do
      migration.new.migrate(direction)
    end
    Issues::Label.reset_column_information
  end

  it "refuses to roll back" do
    expect { migrate(described_class, :down) }
      .to raise_error(ActiveRecord::IrreversibleMigration)
  end

  it "adds the twelve colors and keeps each original color" do
    migrate(AddColorToIssuesLabels, :down)
    migrate(AddColorToIssuesLabels, :up)
    originals = %w[gray blue green red purple teal]
    labels = originals.map { create(:issues_label, color: it) }

    migrate(described_class, :up)

    values = ActiveRecord::Base.connection.select_values(
      "select unnest(enum_range(null::label_color))::text"
    )
    expect(labels.map { Issues::Label.find(it.id).color }).to eq(originals)
    expect(values).to eq(
      originals + %w[
        orange amber yellow lime emerald cyan sky indigo violet fuchsia pink
        rose
      ]
    )
  end
end

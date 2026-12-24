class AddMoreColorsToLabelColor < ActiveRecord::Migration[8.1]
  COLORS = %w[
    orange amber yellow lime emerald cyan sky indigo violet fuchsia pink
    rose
  ].freeze

  def up
    COLORS.each { |color| add_enum_value(:label_color, color) }
  end

  def down
    raise(ActiveRecord::IrreversibleMigration)
  end
end

class AddThemeToUsers < ActiveRecord::Migration[8.1]
  def change
    create_enum(:theme, %w[light dark system_default])
    add_column(
      :users,
      :theme,
      :enum,
      enum_type: :theme,
      null: false,
      default: "system_default"
    )
  end
end

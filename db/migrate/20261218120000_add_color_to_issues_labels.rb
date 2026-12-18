class AddColorToIssuesLabels < ActiveRecord::Migration[8.1]
  def change
    create_enum(:label_color, %w[gray blue green red purple teal])
    add_column(
      :issues_labels,
      :color,
      :enum,
      enum_type: :label_color,
      null: false,
      default: "gray"
    )
  end
end

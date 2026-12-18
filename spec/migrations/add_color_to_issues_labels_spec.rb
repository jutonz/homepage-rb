require "rails_helper"
require Rails.root.join("db/migrate/20261218120000_add_color_to_issues_labels")

RSpec.describe AddColorToIssuesLabels do
  after do
    Issues::Label.reset_column_information
  end

  def migrate(direction)
    ActiveRecord::Migration.suppress_messages do
      described_class.new.migrate(direction)
    end
    Issues::Label.reset_column_information
  end

  it "gives gray to a label that existed before it" do
    label = create(:issues_label, color: "red")
    migrate(:down)

    migrate(:up)

    expect(Issues::Label.find(label.id).color).to eq("gray")
  end
end

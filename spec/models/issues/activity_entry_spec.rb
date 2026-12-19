require "rails_helper"

# == Schema Information
#
# Table name: issues_activity_entries
# Database name: primary
#
#  id                     :bigint           not null, primary key
#  api_token_name         :string
#  from_value             :string
#  kind                   :enum             not null
#  link_reading           :string
#  other_issue_identifier :string
#  to_value               :string
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#  issue_id               :bigint           not null
#  other_issue_id         :bigint
#
# Indexes
#
#  index_issues_activity_entries_on_issue_id        (issue_id)
#  index_issues_activity_entries_on_other_issue_id  (other_issue_id)
#
# Foreign Keys
#
#  fk_rails_...  (issue_id => issues.id) ON DELETE => cascade
#  fk_rails_...  (other_issue_id => issues.id) ON DELETE => nullify
#
RSpec.describe Issues::ActivityEntry do
  it { is_expected.to belong_to(:issue) }
  it { is_expected.to belong_to(:other_issue).class_name("Issue").optional }

  it do
    is_expected.to define_enum_for(:kind)
      .with_values(
        status_changed: "status_changed",
        pr_url_changed: "pr_url_changed",
        link_added: "link_added",
        link_removed: "link_removed",
        parent_changed: "parent_changed",
        created: "created"
      )
      .backed_by_column_of_type(:enum)
      .with_prefix
  end

  it "keeps the copied identifier when the other Issue is deleted" do
    entry = create(:issues_activity_entry, :link_added)
    identifier = entry.other_issue_identifier

    entry.other_issue.destroy!

    entry.reload
    expect(entry.other_issue_id).to be_nil
    expect(entry.other_issue_identifier).to eq(identifier)
    expect(Issues::ActivityEntry.count).to eq(1)
  end
end

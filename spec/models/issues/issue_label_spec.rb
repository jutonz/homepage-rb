require "rails_helper"

# == Schema Information
#
# Table name: issues_issue_labels
# Database name: primary
#
#  id         :bigint           not null, primary key
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  issue_id   :bigint           not null
#  label_id   :bigint           not null
#
# Indexes
#
#  index_issues_issue_labels_on_issue_id_and_label_id  (issue_id,label_id) UNIQUE
#  index_issues_issue_labels_on_label_id               (label_id)
#
# Foreign Keys
#
#  fk_rails_...  (issue_id => issues.id) ON DELETE => cascade
#  fk_rails_...  (label_id => issues_labels.id) ON DELETE => cascade
#
RSpec.describe Issues::IssueLabel do
  it { is_expected.to belong_to(:issue) }

  it do
    is_expected.to belong_to(:label).class_name("Issues::Label")
  end

  it { is_expected.to have_db_index(%i[issue_id label_id]).unique }
  it { is_expected.to have_db_index(:label_id) }

  it do
    is_expected.to have_db_column(:label_id)
      .of_type(:integer)
      .with_options(null: false)
  end

  it "has a valid factory" do
    expect(build(:issues_issue_label)).to be_valid
  end

  it "refuses the same label twice on one issue" do
    existing = create(:issues_issue_label)
    duplicate = build(
      :issues_issue_label, issue: existing.issue, label: existing.label
    )

    expect(duplicate).not_to be_valid
    expect(duplicate.errors[:label]).to include("has already been taken")
  end

  it "refuses the same pair in the database" do
    existing = create(:issues_issue_label)
    duplicate = build(
      :issues_issue_label, issue: existing.issue, label: existing.label
    )

    expect { duplicate.save!(validate: false) }
      .to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "accepts one label on issues of two projects of one user" do
    user = create(:user)
    label = create(:issues_label, user:)
    first = create(:issue, user:)
    second = create(:issue, user:)

    create(:issues_issue_label, issue: first, label:)
    attachment = build(:issues_issue_label, issue: second, label:)

    expect(attachment).to be_valid
    expect(first.project).not_to eq(second.project)
  end

  it "refuses a label of another user" do
    issue = create(:issue)
    label = create(:issues_label)

    attachment = build(:issues_issue_label, issue:, label:)

    expect(attachment).not_to be_valid
    expect(attachment.errors[:label]).to include(
      "must belong to the same user"
    )
  end

  it "stays invalid without a label and raises no error" do
    attachment = build(:issues_issue_label, label: nil)

    expect(attachment).not_to be_valid
    expect(attachment.errors[:label]).to include("must exist")
  end

  it "stays invalid without an issue and raises no error" do
    label = create(:issues_label)
    attachment = build(:issues_issue_label, issue: nil, label:)

    expect(attachment).not_to be_valid
    expect(attachment.errors[:issue]).to include("must exist")
  end
end

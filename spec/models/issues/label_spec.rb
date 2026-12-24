require "rails_helper"

# == Schema Information
#
# Table name: issues_labels
# Database name: primary
#
#  id         :bigint           not null, primary key
#  color      :enum             default("gray"), not null
#  name       :string           not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  user_id    :bigint           not null
#
# Indexes
#
#  index_issues_labels_on_user_id_and_lower_name  (user_id, lower((name)::text)) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (user_id => users.id)
#
RSpec.describe Issues::Label do
  it { is_expected.to belong_to(:user) }

  it do
    is_expected.to have_db_column(:name)
      .of_type(:string)
      .with_options(null: false)
  end

  it do
    is_expected.to define_enum_for(:color)
      .with_values(
        gray: "gray",
        red: "red",
        orange: "orange",
        amber: "amber",
        yellow: "yellow",
        lime: "lime",
        green: "green",
        emerald: "emerald",
        teal: "teal",
        cyan: "cyan",
        sky: "sky",
        blue: "blue",
        indigo: "indigo",
        violet: "violet",
        purple: "purple",
        fuchsia: "fuchsia",
        pink: "pink",
        rose: "rose"
      )
      .backed_by_column_of_type(:enum)
      .with_prefix(:color)
      .validating
  end

  it do
    is_expected.to have_db_column(:color)
      .with_options(null: false, default: "gray")
  end

  it "reads gray on a new label and after a reload" do
    expect(build(:issues_label).color).to eq("gray")
    expect(create(:issues_label).reload.color).to eq("gray")
  end

  it "says what a refused color needs" do
    label = build(:issues_label, color: "slate")

    label.validate

    expect(label.errors[:color]).to eq(["Choose a valid color."])
  end

  it "refuses an unknown color in the database" do
    label = create(:issues_label)

    expect { label.update_columns(color: "slate") }
      .to raise_error(ActiveRecord::StatementInvalid, /invalid input value/)
  end

  it "stores each of the eighteen colors in the database" do
    colors = Issues::Label.colors.keys
    labels = colors.map { create(:issues_label, color: it) }

    expect(labels.map { it.reload.color }).to eq(colors)
    expect(colors.size).to eq(18)
  end

  it "refuses an unknown user in the database" do
    label = build(:issues_label, user: nil, user_id: 0)

    expect { label.save!(validate: false) }
      .to raise_error(ActiveRecord::InvalidForeignKey)
  end

  it do
    is_expected.to have_many(:issue_labels)
      .class_name("Issues::IssueLabel")
      .with_foreign_key(:label_id)
      .dependent(:destroy)
  end

  it { is_expected.to validate_presence_of(:name) }
  it { is_expected.to validate_length_of(:name).is_at_most(50) }
  it { is_expected.to normalize(:name).from("  Bug  ").to("Bug") }

  describe "uniqueness" do
    subject { build(:issues_label) }

    it do
      is_expected.to validate_uniqueness_of(:name)
        .scoped_to(:user_id).case_insensitive
    end
  end

  it do
    is_expected.to have_db_index("user_id, lower((name)::text)").unique
  end

  it "has a valid factory" do
    expect(build(:issues_label)).to be_valid
  end

  it "keeps the case the user typed" do
    label = create(:issues_label, name: "iOS")

    expect(label.reload.name).to eq("iOS")
  end

  it "rejects a name of only spaces" do
    label = build(:issues_label, name: "   ")

    expect(label).not_to be_valid
    expect(label.errors[:name]).to include("can't be blank")
  end

  it "accepts a name of 50 characters and refuses 51" do
    fits = build(:issues_label, name: "a" * 50)
    too_long = build(:issues_label, name: "a" * 51)

    expect(fits).to be_valid
    expect(too_long).not_to be_valid
  end

  it "accepts a comma and inner spaces" do
    label = create(:issues_label, name: "Tech debt, UI")

    expect(label.reload.name).to eq("Tech debt, UI")
  end

  it "rejects a name that differs only in case and spaces" do
    existing = create(:issues_label, name: "Bug")
    label = build(:issues_label, user: existing.user, name: " BUG ")

    expect(label).not_to be_valid
    expect(label.errors[:name]).to include("has already been taken")
  end

  it "accepts a change of only the case of its own name" do
    label = create(:issues_label, name: "ios")

    label.name = "iOS"

    expect(label).to be_valid
  end

  it "allows the same name for another user" do
    existing = create(:issues_label, name: "Bug")
    label = build(:issues_label, name: "Bug")

    expect(label).to be_valid
    expect(existing.user).not_to eq(label.user)
  end

  it "enforces case-insensitive name uniqueness in the database" do
    existing = create(:issues_label, name: "Bug")
    label = build(:issues_label, user: existing.user, name: "BUG")

    expect { label.save!(validate: false) }
      .to raise_error(ActiveRecord::RecordNotUnique, /lower_name/)
  end

  describe ".in_name_order" do
    it "orders by name, ignoring case" do
      user = create(:user)
      create(:issues_label, user:, name: "Zed")
      create(:issues_label, user:, name: "apple")
      create(:issues_label, user:, name: "Banana")

      names = described_class.in_name_order.pluck(:name)

      expect(names).to eq(%w[apple Banana Zed])
    end
  end

  describe "destroy" do
    it "removes its attachments and keeps the issues" do
      issue = create(:issue)
      label = create(:issues_label, user: issue.user)
      other = create(:issues_label, user: issue.user)
      create(:issues_issue_label, issue:, label:)
      kept = create(:issues_issue_label, issue:, label: other)

      label.destroy!

      expect(Issue.exists?(issue.id)).to be(true)
      expect(Issues::IssueLabel.pluck(:id)).to eq([kept.id])
    end

    it "removes its attachments in the database when callbacks are skipped" do
      issue = create(:issue)
      label = create(:issues_label, user: issue.user)
      create(:issues_issue_label, issue:, label:)

      label.delete

      expect(Issues::IssueLabel.count).to eq(0)
      expect(Issue.exists?(issue.id)).to be(true)
    end
  end
end

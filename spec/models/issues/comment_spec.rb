require "rails_helper"

# == Schema Information
#
# Table name: issues_comments
# Database name: primary
#
#  id             :bigint           not null, primary key
#  api_token_name :string
#  body           :text             not null
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  issue_id       :bigint           not null
#
# Indexes
#
#  index_issues_comments_on_issue_id  (issue_id)
#
# Foreign Keys
#
#  fk_rails_...  (issue_id => issues.id) ON DELETE => cascade
#
RSpec.describe Issues::Comment do
  it { is_expected.to belong_to(:issue) }
  it { is_expected.to validate_presence_of(:body) }
  it { is_expected.to validate_length_of(:body).is_at_most(25_000) }

  it do
    is_expected.to normalize(:body).from("a\r\nb\rc").to("a\nb\nc")
  end

  it "counts a Windows line break once against the limit" do
    comment = build(:issues_comment, body: "a" * 24_000 + "\r\n" * 1_000)

    expect(comment).to be_valid
    expect(comment.body.length).to eq(25_000)
  end

  it "counts a multibyte character once against the limit" do
    fits = build(:issues_comment, body: "é" * 25_000)
    over = build(:issues_comment, body: "é" * 25_001)

    expect(fits).to be_valid
    expect(fits.body.bytesize).to eq(50_000)
    expect(over).not_to be_valid
  end

  describe "#edited?" do
    it "is false for a Comment never edited" do
      comment = build(:issues_comment, created_at: 1.hour.ago)
      comment.updated_at = comment.created_at

      expect(comment).not_to be_edited
    end

    it "is true once updated_at passes created_at" do
      comment = build(:issues_comment, created_at: 1.hour.ago)
      comment.updated_at = comment.created_at + 1.second

      expect(comment).to be_edited
    end
  end
end

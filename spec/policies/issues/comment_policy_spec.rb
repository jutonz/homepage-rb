require "rails_helper"

RSpec.describe Issues::CommentPolicy do
  it "inherits from ApplicationPolicy" do
    expect(described_class.superclass).to eq(ApplicationPolicy)
  end

  permissions :show?, :create?, :update?, :destroy? do
    it "grants access when the user owns the Issue" do
      user = build(:user)
      comment = build(:issues_comment, issue: build_stubbed(:issue, user:))

      expect(described_class).to permit(user, comment)
    end

    it "denies access to another user's Issue" do
      comment = build(:issues_comment, issue: build_stubbed(:issue))

      expect(described_class).not_to permit(build(:user), comment)
    end

    it "denies a nil user" do
      comment = build(
        :issues_comment, issue: build_stubbed(:issue, user: nil)
      )

      expect(described_class).not_to permit(nil, comment)
    end

    it "denies access when the Issue is missing" do
      comment = build(:issues_comment, issue: nil)

      expect(described_class).not_to permit(build(:user), comment)
    end
  end

  describe ".scope_for" do
    it "returns only Comments on the user's Issues" do
      user, other_user = create_pair(:user)
      mine = create(:issues_comment, issue: create(:issue, user:))
      create(:issues_comment, issue: create(:issue, user: other_user))

      scope = described_class.scope_for(user)

      expect(scope).to contain_exactly(mine)
    end

    it "returns nothing without a user" do
      create(:issues_comment)

      scope = described_class.scope_for(nil)

      expect(scope).to be_empty
      expect(Issues::Comment.count).to eq(1)
    end
  end
end

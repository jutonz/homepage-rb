require "rails_helper"

RSpec.describe Issues::LinkPolicy do
  it "inherits from ApplicationPolicy" do
    expect(described_class.superclass).to eq(ApplicationPolicy)
  end

  permissions :destroy? do
    it "grants access when the user owns both issues" do
      user = build(:user)
      link = build(
        :issues_link,
        source_issue: build_stubbed(:issue, user:),
        target_issue: build_stubbed(:issue, user:)
      )

      expect(described_class).to permit(user, link)
    end

    it "denies access when the user owns only the source issue" do
      user = build(:user)
      link = build(
        :issues_link,
        source_issue: build_stubbed(:issue, user:),
        target_issue: build_stubbed(:issue)
      )

      expect(described_class).not_to permit(user, link)
    end

    it "denies access when the user owns only the target issue" do
      user = build(:user)
      link = build(
        :issues_link,
        source_issue: build_stubbed(:issue),
        target_issue: build_stubbed(:issue, user:)
      )

      expect(described_class).not_to permit(user, link)
    end

    it "denies a nil user even when both issues have no user" do
      link = build(
        :issues_link,
        source_issue: build_stubbed(:issue, user: nil),
        target_issue: build_stubbed(:issue, user: nil)
      )

      expect(described_class).not_to permit(nil, link)
    end

    it "denies access when an issue is missing" do
      user = build(:user)
      issue = build_stubbed(:issue, user:)
      no_source = build(:issues_link, source_issue: nil, target_issue: issue)
      no_target = build(:issues_link, source_issue: issue, target_issue: nil)

      expect(described_class).not_to permit(user, no_source)
      expect(described_class).not_to permit(user, no_target)
    end
  end

  describe ".scope_for" do
    it "returns only links of the user's issues" do
      user, other_user = create_pair(:user)
      mine = create(:issues_link, source_issue: create(:issue, user:))
      create(:issues_link, source_issue: create(:issue, user: other_user))

      scope = described_class.scope_for(user)

      expect(scope).to contain_exactly(mine)
    end

    it "returns nothing without a user" do
      create(:issues_link)

      scope = described_class.scope_for(nil)

      expect(scope).to be_empty
      expect(Issues::Link.count).to eq(1)
    end
  end
end

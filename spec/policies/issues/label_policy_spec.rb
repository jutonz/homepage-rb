require "rails_helper"

RSpec.describe Issues::LabelPolicy do
  it "inherits from UserOwnedPolicy" do
    expect(described_class.superclass).to eq(UserOwnedPolicy)
  end

  permissions :index?, :new?, :create? do
    it "grants access when user is present" do
      expect(described_class).to permit(build(:user), Issues::Label)
    end

    it "denies access when user is nil" do
      expect(described_class).not_to permit(nil, Issues::Label)
    end
  end

  permissions :edit?, :update?, :destroy? do
    it "grants access when user owns the record" do
      user = build(:user)
      label = build(:issues_label, user:)

      expect(described_class).to permit(user, label)
    end

    it "denies access when user does not own the record" do
      label = build(:issues_label)

      expect(described_class).not_to permit(build(:user), label)
    end
  end

  describe ".scope_for" do
    it "returns only labels belonging to the user" do
      user, other_user = create_pair(:user)
      mine = create(:issues_label, user:)
      create(:issues_label, user: other_user)

      expect(described_class.scope_for(user)).to contain_exactly(mine)
    end
  end
end

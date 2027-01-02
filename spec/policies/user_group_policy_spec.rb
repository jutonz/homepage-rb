require "rails_helper"

RSpec.describe UserGroupPolicy do
  describe "inheritance" do
    it "inherits from UserOwnedPolicy" do
      expect(described_class.superclass).to eq(UserOwnedPolicy)
    end
  end

  describe ".scope_for" do
    it "returns groups the user owns or belongs to, once each" do
      owner, member, other_user = create_list(:user, 3)
      owned = create(:user_group, owner:)
      joined = create(:user_group)
      create(:user_group_membership, user: owner, user_group: joined)
      other = create(:user_group, owner: other_user)
      create(:user_group_membership, user: member, user_group: owned)

      owner_scope = described_class.scope_for(owner)
      member_scope = described_class.scope_for(member)

      expect(owner_scope.to_a).to contain_exactly(owned, joined)
      expect(member_scope.to_a).to contain_exactly(owned)
      expect(owner_scope).not_to include(other)
    end

    it "returns no groups for unauthenticated users" do
      create(:user_group)

      policy_scope = described_class.scope_for(nil)

      expect(policy_scope).to be_empty
    end
  end

  describe "predicates" do
    it "lets the owner show, edit, update and destroy" do
      owner = create(:user)
      user_group = create(:user_group, owner:)

      policy = described_class.new(owner, user_group)

      expect(policy.show?).to eq(true)
      expect(policy.edit?).to eq(true)
      expect(policy.update?).to eq(true)
      expect(policy.destroy?).to eq(true)
    end

    it "lets an owner without a membership row show the group" do
      owner = build_stubbed(:user)
      user_group = build_stubbed(:user_group, owner:)

      policy = described_class.new(owner, user_group)

      expect(policy.show?).to eq(true)
    end

    it "lets a member show but not edit, update or destroy" do
      member = create(:user)
      user_group = create(:user_group, members: [member])

      policy = described_class.new(member, user_group)

      expect(policy.show?).to eq(true)
      expect(policy.edit?).to eq(false)
      expect(policy.update?).to eq(false)
      expect(policy.destroy?).to eq(false)
    end

    it "denies a non-member everything" do
      user_group = create(:user_group)
      stranger = create(:user)

      policy = described_class.new(stranger, user_group)

      expect(policy.show?).to eq(false)
      expect(policy.edit?).to eq(false)
      expect(policy.update?).to eq(false)
      expect(policy.destroy?).to eq(false)
    end

    it "denies a signed-out user everything" do
      user_group = create(:user_group)

      policy = described_class.new(nil, user_group)

      expect(policy.show?).to eq(false)
      expect(policy.edit?).to eq(false)
    end
  end
end

require "rails_helper"

RSpec.describe Galleries::AutoAddTagPolicy do
  permissions :new?, :create?, :destroy? do
    it "grants access when user owns the tag" do
      user = build(:user)
      gallery = build(:gallery, user:)
      tag = build(:galleries_tag, user:, gallery:)
      auto_add_tag_target = build(:galleries_tag, user:, gallery:)
      auto_add_tag = build(:galleries_auto_add_tag, tag:, auto_add_tag: auto_add_tag_target)

      expect(described_class).to permit(user, auto_add_tag)
    end

    it "denies access when user does not own the tag" do
      user = build(:user)
      other_user = build(:user)
      gallery = build(:gallery, user: other_user)
      tag = build(:galleries_tag, user: other_user, gallery:)
      auto_add_tag_target = build(:galleries_tag, user: other_user, gallery:)
      auto_add_tag = build(:galleries_auto_add_tag, tag:, auto_add_tag: auto_add_tag_target)

      expect(described_class).not_to permit(user, auto_add_tag)
    end

    it "denies access when user is nil" do
      gallery = build(:gallery)
      tag = build(:galleries_tag, gallery:)
      auto_add_tag_target = build(:galleries_tag, gallery:)
      auto_add_tag = build(:galleries_auto_add_tag, tag:, auto_add_tag: auto_add_tag_target)

      expect(described_class).not_to permit(nil, auto_add_tag)
    end

    it "denies access when the tag is missing" do
      user = build(:user)
      auto_add_tag = build(:galleries_auto_add_tag, tag: nil)

      expect(described_class).not_to permit(user, auto_add_tag)
    end
  end

  permissions :create? do
    it "denies access when another user owns the auto add tag" do
      user = build(:user)
      gallery = build(:gallery, user:)
      tag = build(:galleries_tag, user:, gallery:)
      foreign_tag = build(:galleries_tag, gallery:, user: build(:user))
      rule = build(
        :galleries_auto_add_tag,
        tag:,
        auto_add_tag: foreign_tag
      )

      expect(described_class).not_to permit(user, rule)
    end

    it "denies access when only the auto add tag is owned" do
      user = build(:user)
      gallery = build(:gallery)
      tag = build(:galleries_tag, gallery:, user: build(:user))
      owned_tag = build(:galleries_tag, gallery:, user:)
      rule = build(
        :galleries_auto_add_tag,
        tag:,
        auto_add_tag: owned_tag
      )

      expect(described_class).not_to permit(user, rule)
    end

    it "denies access without an auto add tag" do
      user = build(:user)
      tag = build(:galleries_tag, user:)
      rule = build(:galleries_auto_add_tag, tag:, auto_add_tag: nil)

      expect(described_class).not_to permit(user, rule)
    end
  end

  permissions :new? do
    it "grants access without an auto add tag" do
      user = build(:user)
      tag = build(:galleries_tag, user:)
      rule = build(:galleries_auto_add_tag, tag:, auto_add_tag: nil)

      expect(described_class).to permit(user, rule)
    end
  end

  permissions :destroy? do
    it "grants access when another user owns the auto add tag" do
      user = build(:user)
      gallery = build(:gallery, user:)
      tag = build(:galleries_tag, user:, gallery:)
      foreign_tag = build(:galleries_tag, gallery:, user: build(:user))
      rule = build(
        :galleries_auto_add_tag,
        tag:,
        auto_add_tag: foreign_tag
      )

      expect(described_class).to permit(user, rule)
    end
  end

  describe ".scope_for" do
    it "returns only auto add tags from tags belonging to the user" do
      user, other_user = create_pair(:user)
      user_gallery = create(:gallery, user:)
      other_gallery = create(:gallery, user: other_user)
      user_tag = create(:galleries_tag, user:, gallery: user_gallery)
      user_auto_tag = create(:galleries_tag, user:, gallery: user_gallery)
      other_tag = create(
        :galleries_tag,
        user: other_user,
        gallery: other_gallery
      )
      other_auto_tag = create(
        :galleries_tag,
        user: other_user,
        gallery: other_gallery
      )
      user_auto_add_tag = create(
        :galleries_auto_add_tag,
        tag: user_tag,
        auto_add_tag: user_auto_tag
      )
      create(
        :galleries_auto_add_tag,
        tag: other_tag,
        auto_add_tag: other_auto_tag
      )

      policy_scope = described_class.scope_for(user)

      expect(policy_scope).to contain_exactly(user_auto_add_tag)
    end

    it "returns an empty collection when user is nil" do
      user = create(:user)
      gallery = create(:gallery, user:)
      tag = create(:galleries_tag, user:, gallery:)
      auto_tag = create(:galleries_tag, user:, gallery:)
      create(:galleries_auto_add_tag, tag:, auto_add_tag: auto_tag)

      policy_scope = described_class.scope_for(nil)

      expect(policy_scope).to be_empty
    end
  end
end

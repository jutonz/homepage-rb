require "rails_helper"

RSpec.describe UserPolicy do
  it "inherits from ApplicationPolicy" do
    expect(described_class.superclass).to eq(ApplicationPolicy)
  end

  permissions :show?, :update? do
    it "grants access when the record is the user" do
      user = build_stubbed(:user)

      expect(described_class).to permit(user, user)
    end

    it "denies access when the record is another user" do
      user = build_stubbed(:user)
      other = build_stubbed(:user)

      expect(described_class).not_to permit(user, other)
    end

    it "denies access when user is nil" do
      other = build_stubbed(:user)

      expect(described_class).not_to permit(nil, other)
    end
  end
end

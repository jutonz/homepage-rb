require "rails_helper"

RSpec.describe SharedBills::PayorPolicy do
  permissions :show?, :update?, :destroy? do
    it "grants access when user owns the shared bill" do
      user = build(:user)
      shared_bill = build(:shared_bill, user:)
      payor = build(:shared_bills_payor, shared_bill:)

      expect(described_class).to permit(user, payor)
    end

    it "denies access when user does not own the shared bill" do
      user, other_user = build_pair(:user)
      shared_bill = build(:shared_bill, user: other_user)
      payor = build(:shared_bills_payor, shared_bill:)

      expect(described_class).not_to permit(user, payor)
    end

    it "denies access when the shared bill is missing" do
      user = build(:user)
      payor = build(:shared_bills_payor, shared_bill: nil)

      expect(described_class).not_to permit(user, payor)
    end
  end
end

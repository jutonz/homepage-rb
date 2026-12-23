# == Schema Information
#
# Table name: shared_bills_bills
# Database name: primary
#
#  id             :bigint           not null, primary key
#  period_end     :datetime         not null
#  period_start   :datetime         not null
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  shared_bill_id :bigint           not null
#
# Indexes
#
#  index_shared_bills_bills_on_shared_bill_id  (shared_bill_id)
#
# Foreign Keys
#
#  fk_rails_...  (shared_bill_id => shared_bills_shared_bills.id)
#
require "rails_helper"

RSpec.describe SharedBills::Bill do
  it { is_expected.to belong_to(:shared_bill) }
  it { is_expected.to have_many(:payor_bills) }
  it { is_expected.to have_many(:payors) }
  it { is_expected.to validate_presence_of(:period_start) }
  it { is_expected.to validate_presence_of(:period_end) }

  describe "period_end_after_period_start" do
    it "is invalid when period_end is before period_start" do
      bill = build(
        :shared_bills_bill,
        period_start: Time.current,
        period_end: 1.day.ago
      )

      bill.validate

      expect(bill.errors[:period_end])
        .to include("must be after period start")
    end

    it "is valid when period_end is after period_start" do
      bill = build(
        :shared_bills_bill,
        period_start: 1.day.ago,
        period_end: Time.current
      )

      bill.validate

      expect(bill.errors[:period_end]).to be_empty
    end

    it "does not raise when both periods are nil" do
      bill = build(:shared_bills_bill, period_start: nil, period_end: nil)

      expect { bill.validate }.not_to raise_error
    end
  end

  describe ".with_payor_info" do
    it "calculates total_amount as sum of payor_bills" do
      bill = create(:shared_bills_bill)
      create(:shared_bills_payor_bill, bill:, amount_cents: 1)
      create(:shared_bills_payor_bill, bill:, amount_cents: 2)

      result = described_class.with_payor_info.find(bill.id)

      expect(result.total_amount).to eql(3)
    end

    it "returns 0 when bill has no payor_bills" do
      bill = create(:shared_bills_bill)

      result = described_class.with_payor_info.find(bill.id)

      expect(result.total_amount).to eql(0)
    end

    it "updates total_amount when payor_bills change" do
      bill = create(:shared_bills_bill)
      payor_bill = create(:shared_bills_payor_bill, bill:, amount_cents: 1)

      result = described_class.with_payor_info.find(bill.id)
      expect(result.total_amount).to eql(1)

      payor_bill.update!(amount_cents: 2)

      result = described_class.with_payor_info.find(bill.id)
      expect(result.total_amount).to eql(2)
    end

    it "returns true for all_payors_paid when all payors have paid" do
      bill = create(
        :shared_bills_bill,
        payor_bills: build_pair(:shared_bills_payor_bill, :paid)
      )

      result = described_class.with_payor_info.find(bill.id)

      expect(result.all_payors_paid).to be(true)
    end

    it "returns false for all_payors_paid when some payors haven't paid" do
      bill = create(:shared_bills_bill)
      create(:shared_bills_payor_bill, :paid, bill:)
      create(:shared_bills_payor_bill, :unpaid, bill:)

      result = described_class.with_payor_info.find(bill.id)

      expect(result.all_payors_paid).to be(false)
    end

    it "returns false for all_payors_paid when no payors exist" do
      bill = create(:shared_bills_bill)

      result = described_class.with_payor_info.find(bill.id)

      expect(result.all_payors_paid).to be(false)
    end
  end
end

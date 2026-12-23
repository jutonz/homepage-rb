# == Schema Information
#
# Table name: shared_bills_payor_bills
# Database name: primary
#
#  id           :bigint           not null, primary key
#  amount_cents :integer          not null
#  paid         :boolean          default(FALSE), not null
#  created_at   :datetime         not null
#  updated_at   :datetime         not null
#  bill_id      :bigint           not null
#  payor_id     :bigint           not null
#
# Indexes
#
#  index_shared_bills_payor_bills_on_bill_id               (bill_id)
#  index_shared_bills_payor_bills_on_bill_id_and_payor_id  (bill_id,payor_id) UNIQUE
#  index_shared_bills_payor_bills_on_payor_id              (payor_id)
#
# Foreign Keys
#
#  fk_rails_...  (bill_id => shared_bills_bills.id)
#  fk_rails_...  (payor_id => shared_bills_payors.id)
#
require "rails_helper"

RSpec.describe SharedBills::PayorBill do
  subject { build(:shared_bills_payor_bill) }

  it { is_expected.to belong_to(:bill) }
  it { is_expected.to belong_to(:payor) }
  it { is_expected.not_to allow_value(nil).for(:paid) }
  it do
    is_expected.to validate_numericality_of(:amount).is_greater_than(0)
  end
  it do
    is_expected.to(
      validate_uniqueness_of(:payor_id).scoped_to(:bill_id)
    )
  end

  it "allows the same payor on two different bills" do
    payor = create(:shared_bills_payor)
    create(:shared_bills_payor_bill, payor:)

    second = build(:shared_bills_payor_bill, payor:)

    expect(second).to be_valid
  end

  it "refuses a duplicate bill and payor at the database" do
    existing = create(:shared_bills_payor_bill)
    duplicate = build(
      :shared_bills_payor_bill,
      bill: existing.bill,
      payor: existing.payor
    )

    expect {
      duplicate.save!(validate: false)
    }.to raise_error(
      ActiveRecord::RecordNotUnique,
      /index_shared_bills_payor_bills_on_bill_id_and_payor_id/
    )
  end
end

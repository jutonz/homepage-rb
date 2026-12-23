require "rails_helper"

RSpec.describe UserSeedJob do
  it "seeds shared bills with two payors and their bill amounts" do
    user = create(:user)

    described_class.perform_now(user)

    shared_bills = user.shared_bills
    expect(shared_bills.count).to eql(2)
    shared_bills.each do |shared_bill|
      expect(shared_bill.payors.count).to eql(2)
      expect(shared_bill.bills.count).to eql(48)
      shared_bill.bills.each do |bill|
        expect(bill.payor_bills.map(&:payor)).to match_array(
          shared_bill.payors
        )
        expect(bill.payor_bills.map(&:amount_cents)).to eql([1000, 1000])
      end
    end
  end
end

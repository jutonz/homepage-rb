require "rails_helper"

RSpec.describe SharedBills::BillForm do
  describe "#initialize" do
    it "initializes with a new bill" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payor1 = create(:shared_bills_payor, shared_bill:)
      payor2 = create(:shared_bills_payor, shared_bill:)
      bill = shared_bill.bills.new

      form = described_class.new(bill:, shared_bill:)

      expect(form.payor_amounts.keys).to match_array([
        payor1.id.to_s,
        payor2.id.to_s
      ])
      expect(form.payor_amounts[payor1.id.to_s][:selected]).to be(true)
      expect(form.payor_amounts[payor1.id.to_s][:amount]).to be_nil
    end

    it "initializes with an existing bill" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payor1 = create(:shared_bills_payor, shared_bill:)
      payor2 = create(:shared_bills_payor, shared_bill:)
      payor3 = create(:shared_bills_payor, shared_bill:)
      bill = create(:shared_bills_bill, shared_bill:)
      create(
        :shared_bills_payor_bill,
        bill:,
        payor: payor1,
        amount_cents: 2500
      )
      create(
        :shared_bills_payor_bill,
        bill:,
        payor: payor2,
        amount_cents: 2531
      )

      form = described_class.new(bill:, shared_bill:)

      expect(form.payor_amounts[payor1.id.to_s][:selected]).to be(true)
      expect(form.payor_amounts[payor1.id.to_s][:amount]).to eql("25.00")
      expect(form.payor_amounts[payor2.id.to_s][:amount]).to eql("25.31")
      expect(form.payor_amounts[payor3.id.to_s]).to be_nil
    end

    it "keeps the paid state of an existing bill's payors" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      paid_payor = create(:shared_bills_payor, shared_bill:)
      unpaid_payor = create(:shared_bills_payor, shared_bill:)
      bill = create(:shared_bills_bill, shared_bill:)
      create(:shared_bills_payor_bill, bill:, payor: paid_payor, paid: true)
      create(:shared_bills_payor_bill, bill:, payor: unpaid_payor, paid: false)

      form = described_class.new(bill:, shared_bill:)

      expect(form.payor_amounts[paid_payor.id.to_s][:paid]).to be(true)
      expect(form.payor_amounts[unpaid_payor.id.to_s][:paid]).to be(false)
    end
  end

  describe "validations" do
    it "rejects a blank amount for a selected payor" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payor = create(:shared_bills_payor, shared_bill:)
      bill = shared_bill.bills.new
      form = described_class.new(bill:, shared_bill:)

      form.period_start = 1.month.ago
      form.period_end = Time.current
      form.payor_amounts = {
        payor.id.to_s => {selected: true, amount: ""}
      }

      expect(form.save).to be(false)
      expect(form.errors[:amount]).to eql(["is not a number"])
      expect(form.errors[:amount_cents]).to be_empty
    end

    ["0", "-5"].each do |amount|
      it "rejects the amount #{amount} for a selected payor" do
        user = create(:user)
        shared_bill = create(:shared_bill, user:)
        payor = create(:shared_bills_payor, shared_bill:)
        bill = shared_bill.bills.new
        form = described_class.new(bill:, shared_bill:)

        form.period_start = 1.month.ago
        form.period_end = Time.current
        form.payor_amounts = {
          payor.id.to_s => {selected: true, amount:}
        }

        expect(form.save).to be(false)
        expect(form.errors[:amount]).to eql(["must be greater than 0"])
      end
    end

    it "rejects a non-numeric amount for a selected payor" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payor = create(:shared_bills_payor, shared_bill:)
      bill = shared_bill.bills.new
      form = described_class.new(bill:, shared_bill:)

      form.period_start = 1.month.ago
      form.period_end = Time.current
      form.payor_amounts = {
        payor.id.to_s => {selected: true, amount: "abc"}
      }

      expect(form.save).to be(false)
      expect(form.errors[:amount]).to eql(["is not a number"])
    end

    it "errors if payor_id doesn't belong to the SharedBill" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      other_payor = create(:shared_bills_payor)
      bill = shared_bill.bills.new
      form = described_class.new(bill:, shared_bill:)

      form.payor_amounts = {
        other_payor.id.to_s => {selected: true, amount: "1.00"}
      }

      expect(form.valid?).to be(false)
      expect(form.errors[:payor_id]).to eql(["must belong to shared bill"])
      expect(form.save).to be(false)
      expect(SharedBills::Bill.count).to eql(0)
    end

    it "has no payor_id error for payors of its own shared bill" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payor = create(:shared_bills_payor, shared_bill:)
      bill = shared_bill.bills.new
      form = described_class.new(bill:, shared_bill:)

      form.payor_amounts = {
        payor.id.to_s => {selected: true, amount: "1.00"}
      }
      form.valid?

      expect(form.errors[:payor_id]).to be_empty
    end
  end

  describe "#save" do
    it "saves a new bill with payor bills" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payor1 = create(:shared_bills_payor, shared_bill:)
      payor2 = create(:shared_bills_payor, shared_bill:)
      bill = shared_bill.bills.new
      form = described_class.new(bill:, shared_bill:)

      form.period_start = 1.month.ago
      form.period_end = Time.current
      form.payor_amounts = {
        payor1.id.to_s => {selected: true, amount: "10.00"},
        payor2.id.to_s => {selected: true, amount: "15.00"}
      }

      expect(form.save).to be(true)
      expect(bill.persisted?).to be(true)
      expect(bill.payor_bills.count).to eql(2)

      pb1 = bill.payor_bills.find_by(payor: payor1)
      expect(pb1.amount_cents).to eql(1000)
      expect(pb1.paid).to be(false)

      pb2 = bill.payor_bills.find_by(payor: payor2)
      expect(pb2.amount_cents).to eql(1500)
      expect(pb2.paid).to be(false)
    end

    {
      "25.31" => 2531,
      "25" => 2500,
      "2531" => 253_100,
      "25.325" => 2533,
      "25.314" => 2531
    }.each do |amount, cents|
      it "saves the amount #{amount} as #{cents} cents" do
        user = create(:user)
        shared_bill = create(:shared_bill, user:)
        payor = create(:shared_bills_payor, shared_bill:)
        bill = shared_bill.bills.new
        form = described_class.new(bill:, shared_bill:)
        form.assign(
          period_start: 1.month.ago,
          period_end: Time.current,
          payor_amounts: {payor.id.to_s => {selected: "1", amount:}}
        )

        result = form.save

        expect(result).to be(true)
        expect(form.errors).to be_empty
        expect(bill.payor_bills.first.amount_cents).to eql(cents)
      end
    end

    it "keeps each amount when an edit form resaves unchanged" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      whole = create(:shared_bills_payor, shared_bill:)
      fractional = create(:shared_bills_payor, shared_bill:)
      bill = create(:shared_bills_bill, shared_bill:)
      create(:shared_bills_payor_bill, bill:, payor: whole, amount_cents: 2500)
      create(
        :shared_bills_payor_bill,
        bill:,
        payor: fractional,
        amount_cents: 2531
      )
      form = described_class.new(bill:, shared_bill:)
      form.assign(
        period_start: form.period_start,
        period_end: form.period_end,
        payor_amounts: form.payor_amounts
      )

      result = form.save

      expect(result).to be(true)
      expect(bill.reload.payor_bills.find_by(payor: whole).amount_cents)
        .to eql(2500)
      expect(bill.payor_bills.find_by(payor: fractional).amount_cents)
        .to eql(2531)
    end

    it "saves an edited amount of 30.50 as 3050 cents" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payor = create(:shared_bills_payor, shared_bill:)
      bill = create(:shared_bills_bill, shared_bill:)
      create(:shared_bills_payor_bill, bill:, payor:, amount_cents: 2500)
      form = described_class.new(bill:, shared_bill:)
      form.assign(
        period_start: form.period_start,
        period_end: form.period_end,
        payor_amounts: {payor.id.to_s => {selected: "1", amount: "30.50"}}
      )

      result = form.save

      expect(result).to be(true)
      expect(bill.reload.payor_bills.first.amount_cents).to eql(3050)
    end

    it "persists the submitted period" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payor = create(:shared_bills_payor, shared_bill:)
      bill = shared_bill.bills.new
      form = described_class.new(bill:, shared_bill:)
      period_start = Time.zone.parse("2026-01-01")
      period_end = Time.zone.parse("2026-01-31")
      form.assign(
        period_start:,
        period_end:,
        payor_amounts: {payor.id.to_s => {selected: "1", amount: "10.00"}}
      )

      result = form.save

      expect(result).to be(true)
      expect(bill.reload.period_start).to eql(period_start)
      expect(bill.reload.period_end).to eql(period_end)
    end

    it "does not save a payor from another shared bill" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payor = create(:shared_bills_payor, shared_bill:)
      other_payor = create(:shared_bills_payor)
      bill = shared_bill.bills.new
      form = described_class.new(bill:, shared_bill:)
      form.assign(
        period_start: 1.month.ago,
        period_end: Time.current,
        payor_amounts: {
          payor.id.to_s => {selected: "1", amount: "10.00"},
          other_payor.id.to_s => {selected: "1", amount: "10.00"}
        }
      )

      result = form.save

      expect(result).to be(false)
      expect(bill.persisted?).to be(false)
      expect(SharedBills::PayorBill.count).to eql(0)
    end

    it "skips a payor whose selected value is \"0\"" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      selected_payor = create(:shared_bills_payor, shared_bill:)
      unselected_payor = create(:shared_bills_payor, shared_bill:)
      bill = shared_bill.bills.new
      form = described_class.new(bill:, shared_bill:)
      form.assign(
        period_start: 1.month.ago,
        period_end: Time.current,
        payor_amounts: {
          selected_payor.id.to_s => {selected: "1", amount: "10.00"},
          unselected_payor.id.to_s => {selected: "0", amount: "15.00"}
        }
      )

      result = form.save

      expect(result).to be(true)
      expect(bill.payors).to contain_exactly(selected_payor)
    end

    it "saves bill with only selected payors" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payor1 = create(:shared_bills_payor, shared_bill:)
      payor2 = create(:shared_bills_payor, shared_bill:)
      bill = shared_bill.bills.new
      form = described_class.new(bill:, shared_bill:)

      form.period_start = 1.month.ago
      form.period_end = Time.current
      form.payor_amounts = {
        payor1.id.to_s => {selected: true, amount: "10.00"},
        payor2.id.to_s => {selected: false, amount: "15.00"}
      }

      expect(form.save).to be(true)
      expect(bill.payor_bills.count).to eql(1)
      expect(bill.payor_bills.first.payor).to eql(payor1)
    end

    it "updates an existing bill and replaces payor bills" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payor1 = create(:shared_bills_payor, shared_bill:)
      payor2 = create(:shared_bills_payor, shared_bill:)
      bill = create(:shared_bills_bill, shared_bill:)
      old_pb = create(
        :shared_bills_payor_bill,
        bill:,
        payor: payor1,
        amount_cents: 1000
      )
      form = described_class.new(bill:, shared_bill:)

      form.period_start = 1.month.ago
      form.period_end = Time.current
      form.payor_amounts = {
        payor2.id.to_s => {selected: true, amount: "20.00", paid: true}
      }

      expect(form.save).to be(true)
      expect(bill.payor_bills.count).to eql(1)
      expect(SharedBills::PayorBill.exists?(old_pb.id)).to be(false)
      expect(bill.payor_bills.first.payor).to eql(payor2)
      expect(bill.payor_bills.first.amount_cents).to eql(2000)
      expect(bill.payor_bills.first.paid).to be(true)
    end

    it "saves paid status for payor bills" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payor1 = create(:shared_bills_payor, shared_bill:)
      payor2 = create(:shared_bills_payor, shared_bill:)
      bill = shared_bill.bills.new
      form = described_class.new(bill:, shared_bill:)

      form.assign(
        period_start: 1.month.ago,
        period_end: Time.current,
        payor_amounts: {
          payor1.id.to_s => {selected: true, amount: "10.00", paid: true},
          payor2.id.to_s => {
            selected: true,
            amount: "15.00",
            paid: false
          }
        }
      )

      expect(form.save).to be(true)
      pb1 = bill.payor_bills.find_by(payor: payor1)
      expect(pb1.paid).to be(true)

      pb2 = bill.payor_bills.find_by(payor: payor2)
      expect(pb2.paid).to be(false)
    end

    it "saves a selected payor with paid absent as unpaid" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payor = create(:shared_bills_payor, shared_bill:)
      bill = shared_bill.bills.new
      form = described_class.new(bill:, shared_bill:)
      form.assign(
        period_start: 1.month.ago,
        period_end: Time.current,
        payor_amounts: {payor.id.to_s => {selected: "1", amount: "10.00"}}
      )

      expect(form.save).to be(true)

      expect(bill.payor_bills.find_by(payor:).paid).to be(false)
    end

    it "saves a selected payor with paid \"0\" as unpaid" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      payor = create(:shared_bills_payor, shared_bill:)
      bill = shared_bill.bills.new
      form = described_class.new(bill:, shared_bill:)
      form.assign(
        period_start: 1.month.ago,
        period_end: Time.current,
        payor_amounts: {
          payor.id.to_s => {selected: "1", amount: "10.00", paid: "0"}
        }
      )

      expect(form.save).to be(true)

      expect(bill.payor_bills.find_by(payor:).paid).to be(false)
    end

    it "returns false when invalid" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      bill = shared_bill.bills.new
      form = described_class.new(bill:, shared_bill:)

      form.period_start = 1.month.ago
      form.period_end = nil
      form.payor_amounts = {}

      expect(form.save).to be(false)
      expect(bill.persisted?).to be(false)
    end

    it "saves a bill without payor amounts" do
      user = create(:user)
      shared_bill = create(:shared_bill, user:)
      bill = shared_bill.bills.new
      form = described_class.new(bill:, shared_bill:)
      form.assign(period_start: 1.month.ago, period_end: Time.current)

      result = form.save

      expect(result).to be(true)
      expect(bill.payor_bills).to be_empty
    end
  end
end

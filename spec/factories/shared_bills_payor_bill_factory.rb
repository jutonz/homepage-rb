FactoryBot.define do
  factory :shared_bills_payor_bill,
    class: "SharedBills::PayorBill" do
    association :bill, factory: :shared_bills_bill
    association :payor, factory: :shared_bills_payor
    sequence(:amount_cents) { (it * 100) + 1000 }
    paid

    trait(:paid) { paid { true } }
    trait(:unpaid) { paid { false } }
  end
end

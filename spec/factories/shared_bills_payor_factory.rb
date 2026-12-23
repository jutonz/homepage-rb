FactoryBot.define do
  factory :shared_bills_payor,
    class: "SharedBills::Payor" do
    association :shared_bill, factory: :shared_bill
    sequence(:name) { "Payor #{it}" }
  end
end

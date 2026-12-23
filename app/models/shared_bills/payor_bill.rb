# typed: strict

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
module SharedBills
  class PayorBill < ActiveRecord::Base
    belongs_to :bill, class_name: "SharedBills::Bill"
    belongs_to :payor, class_name: "SharedBills::Payor"

    monetize :amount_cents, numericality: {greater_than: 0}
    validates :paid, inclusion: {in: [true, false]}
    validates :payor_id, uniqueness: {scope: :bill_id}
  end
end

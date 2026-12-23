# typed: strict

# == Schema Information
#
# Table name: shared_bills_payors
# Database name: primary
#
#  id             :bigint           not null, primary key
#  name           :string           not null
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  shared_bill_id :bigint           not null
#
# Indexes
#
#  index_shared_bills_payors_on_shared_bill_id  (shared_bill_id)
#
# Foreign Keys
#
#  fk_rails_...  (shared_bill_id => shared_bills_shared_bills.id)
#
module SharedBills
  class Payor < ActiveRecord::Base
    belongs_to :shared_bill,
      class_name: "SharedBills::SharedBill"
    has_many :payor_bills,
      class_name: "SharedBills::PayorBill",
      foreign_key: :payor_id,
      dependent: :destroy
    has_many :bills,
      through: :payor_bills,
      class_name: "SharedBills::Bill"

    validates :name, presence: true
  end
end

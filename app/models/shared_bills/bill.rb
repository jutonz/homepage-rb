# typed: strict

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
module SharedBills
  class Bill < ActiveRecord::Base
    belongs_to :shared_bill,
      class_name: "SharedBills::SharedBill"
    has_many :payor_bills,
      class_name: "SharedBills::PayorBill",
      foreign_key: :bill_id,
      dependent: :destroy
    has_many :payors,
      through: :payor_bills,
      class_name: "SharedBills::Payor"

    validates :period_start, presence: true
    validates :period_end, presence: true
    validate :period_end_after_period_start

    sig { returns(ActiveRecord::Relation) }
    def self.with_payor_info
      select(
        "#{table_name}.*",
        "(SELECT COALESCE(SUM(amount_cents), 0)
          FROM shared_bills_payor_bills
          WHERE bill_id = #{table_name}.id) AS total_amount",
        "(SELECT COALESCE(BOOL_AND(paid), false)
          FROM shared_bills_payor_bills
          WHERE bill_id = #{table_name}.id) AS all_payors_paid"
      )
    end

    NilableTime = T.type_alias { T.nilable(ActiveSupport::TimeWithZone) }
    private_constant :NilableTime

    private

    sig { void }
    def period_end_after_period_start
      period_end = T.let(self.period_end, NilableTime)
      period_start = T.let(self.period_start, NilableTime)

      return if period_end.blank? || period_start.blank?

      if period_end < period_start
        errors.add(:period_end, "must be after period start")
      end
    end
  end
end

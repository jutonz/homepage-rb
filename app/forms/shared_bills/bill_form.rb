# typed: strict

module SharedBills
  class BillForm
    include ActiveModel::Model

    PeriodValue = T.type_alias {
      T.nilable(T.any(Time, ActiveSupport::TimeWithZone, String))
    }
    PayorAmounts = T.type_alias {
      T.any(
        T::Hash[T.any(String, Symbol), T.untyped],
        ActionController::Parameters
      )
    }
    FormParams = T.type_alias {
      T.any(ActionController::Parameters, T::Hash[Symbol, T.untyped])
    }

    sig { returns(PeriodValue) }
    attr_accessor :period_start

    sig { returns(PeriodValue) }
    attr_accessor :period_end

    sig { returns(PayorAmounts) }
    attr_accessor :payor_amounts

    sig { returns(SharedBills::Bill) }
    attr_reader :bill

    sig { returns(SharedBills::SharedBill) }
    attr_reader :shared_bill

    sig do
      params(bill: SharedBills::Bill, shared_bill: SharedBills::SharedBill)
        .void
    end
    def initialize(bill:, shared_bill:)
      @bill = bill
      @shared_bill = shared_bill
      @period_start = T.let(bill.period_start, PeriodValue)
      @period_end = T.let(bill.period_end, PeriodValue)

      @payor_amounts = T.let({}, PayorAmounts)
      if bill.persisted?
        bill.payor_bills.each do |pb| # mutineer:disable-line collection_method -- return value unused
          @payor_amounts[pb.payor_id.to_s] = {
            selected: true,
            amount: Money.from_cents(pb.amount_cents).to_s,
            paid: pb.paid
          }
        end
      else
        # Default: all payors selected with blank amount, not paid
        shared_bill.payors.each do |payor| # mutineer:disable-line collection_method -- return value unused
          @payor_amounts[payor.id.to_s] = {
            selected: true,
            amount: nil,
            paid: false
          }
        end
      end
    end

    validate :payors_belong_to_shared_bill

    sig { params(params: FormParams).void }
    def assign(params)
      @period_start = params[:period_start]
      @period_end = params[:period_end]
      @payor_amounts = params.fetch(:payor_amounts, {})
    end

    sig { params(context: T.untyped).returns(T::Boolean) }
    def valid?(context = nil)
      super.tap { merge_errors }
    end

    sig { returns(T::Boolean) }
    def save
      if invalid?
        merge_errors
        return false
      end

      bill.update!(
        period_start:,
        period_end:,
        payor_bills: build_payor_bills
      )

      true
    rescue ActiveRecord::RecordInvalid
      merge_errors
      false
    end

    sig { returns(T::Array[SharedBills::PayorBill]) }
    def build_payor_bills
      @payor_amounts.to_h.filter_map do |payor_id, data|
        next unless is_selected(data)

        paid = data[:paid] == "1" || data[:paid] == true

        SharedBills::PayorBill.new(
          bill:,
          payor_id:,
          amount: data[:amount],
          paid:
        )
      end
    end

    sig { void }
    def merge_errors
      bill.errors.messages.each do |attr, message|
        errors.add(attr, message.join(", "))
      end

      bill.payor_bills.each do |payor_bill| # mutineer:disable-line collection_method -- return value unused
        payor_bill.errors.messages.each do |attr, message| # mutineer:disable-line collection_method -- return value unused
          errors.add(attr, message.join(", "))
        end
      end
    end

    sig { returns(T::Boolean) }
    def persisted? = bill.persisted?

    sig { returns(T.nilable(T::Array[T.untyped])) }
    def to_key = bill.to_key

    sig { returns(SharedBills::BillForm) }
    def to_model = self

    sig { returns(ActiveModel::Name) }
    def model_name
      ActiveModel::Name.new(self.class, nil, "Bill")
    end

    private

    sig { void }
    def payors_belong_to_shared_bill
      allowed_payor_ids = shared_bill.payors.map { it.id.to_s }
      payor_amounts.keys.each do |payor_id| # mutineer:disable-line collection_method -- return value unused
        unless payor_id.in?(allowed_payor_ids)
          errors.add(:payor_id, "must belong to shared bill")
        end
      end
    end

    sig { params(data: T.untyped).returns(T::Boolean) }
    def is_selected(data)
      selected_value = data[:selected] || data["selected"]
      # Checkbox sends "1" for checked, nothing for unchecked
      return false if selected_value.nil?
      # Controller params have indifferent access, so a JSON `false` reaches
      # here as false, not nil.
      return false if selected_value == false
      return false if selected_value == "0"

      true
    end
  end
end

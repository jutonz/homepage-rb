# typed: strict

module SharedBills
  class BillForm
    include ActiveModel::Model

    PeriodValue = T.type_alias {
      T.nilable(T.any(Time, ActiveSupport::TimeWithZone, String))
    }
    PayeeAmounts = T.type_alias {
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

    sig { returns(PayeeAmounts) }
    attr_accessor :payee_amounts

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

      # payee_amounts is a hash:
      # { payee_id => { selected: true/false, amount: int, paid: bool } }
      @payee_amounts = T.let({}, PayeeAmounts)
      if bill.persisted?
        bill.payee_bills.each do |pb|
          @payee_amounts[pb.payee_id.to_s] = {
            selected: true,
            amount: pb.amount_cents,
            paid: pb.paid
          }
        end
      else
        # Default: all payees selected with blank amount, not paid
        shared_bill.payees.each do |payee|
          @payee_amounts[payee.id.to_s] = {
            selected: true,
            amount: nil,
            paid: false
          }
        end
      end
    end

    validate :payees_belong_to_shared_bill

    sig { params(params: FormParams).void }
    def assign(params)
      @period_start = params[:period_start]
      @period_end = params[:period_end]
      @payee_amounts = params.fetch(:payee_amounts, {})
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
        payee_bills: build_payee_bills
      )

      true
    rescue ActiveRecord::RecordInvalid
      merge_errors
      false
    end

    sig { returns(T::Array[SharedBills::PayeeBill]) }
    def build_payee_bills
      @payee_amounts.to_h.filter_map do |payee_id, data|
        next unless is_selected(data)

        paid = data[:paid] == "1" || data[:paid] == true

        SharedBills::PayeeBill.new(
          bill:,
          payee_id:,
          amount_cents: data[:amount],
          paid:
        )
      end
    end

    sig { void }
    def merge_errors
      bill.errors.messages.each do |attr, message|
        errors.add(attr, message.join(", "))
      end

      bill.payee_bills.each do |payee_bill|
        payee_bill.errors.messages.each do |attr, message|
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
    def payees_belong_to_shared_bill
      allowed_payee_ids = shared_bill.payees.map { it.id.to_s }
      payee_amounts.keys.each do |payee_id|
        unless payee_id.in?(allowed_payee_ids)
          errors.add(:payee_id, "must belong to shared bill")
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

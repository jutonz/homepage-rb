# typed: strict

module SharedBills
  class BillsController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def new
      shared_bill = find_shared_bill
      bill = authorize(shared_bill.bills.new)
      @shared_bill = T.let(shared_bill, T.nilable(SharedBills::SharedBill))
      @bill = T.let(bill, T.nilable(SharedBills::Bill))
      @bill_form = T.let(
        SharedBills::BillForm.new(bill:, shared_bill:),
        T.nilable(SharedBills::BillForm)
      )
    end

    sig { void }
    def edit
      shared_bill = find_shared_bill
      bill = authorize(find_bill(shared_bill))
      @shared_bill = shared_bill
      @bill = bill
      @bill_form = SharedBills::BillForm.new(bill:, shared_bill:)
    end

    sig { void }
    def create
      shared_bill = find_shared_bill
      bill = authorize(shared_bill.bills.new)
      @shared_bill = shared_bill
      @bill = bill
      @bill_form = SharedBills::BillForm.new(bill:, shared_bill:)

      @bill_form.assign(bill_form_params)

      if @bill_form.save
        period = [
          T.must(@bill_form.period_start).to_date,
          T.must(@bill_form.period_end).to_date
        ].join(" - ")
        redirect_to(
          shared_bill_path(@shared_bill),
          notice: "Bill for #{period} was added."
        )
      else
        render(:new, status: :unprocessable_content)
      end
    end

    sig { void }
    def update
      shared_bill = find_shared_bill
      bill = authorize(find_bill(shared_bill))
      @shared_bill = shared_bill
      @bill = bill
      @bill_form = SharedBills::BillForm.new(bill:, shared_bill:)

      @bill_form.assign(bill_form_params)

      if @bill_form.save
        period = [
          T.must(@bill_form.period_start).to_date,
          T.must(@bill_form.period_end).to_date
        ].join(" - ")
        redirect_to(
          shared_bill_path(@shared_bill),
          notice: "Bill for #{period} was updated."
        )
      else
        render(:edit, status: :unprocessable_content)
      end
    end

    sig { void }
    def destroy
      shared_bill = find_shared_bill
      bill = authorize(find_bill(shared_bill))
      @shared_bill = shared_bill
      @bill = bill

      bill.destroy!

      period = "#{bill.period_start.to_date} - #{bill.period_end.to_date}"
      redirect_to(
        shared_bill_path(shared_bill),
        status: :see_other,
        notice: "Bill for #{period} has been removed."
      )
    end

    private

    sig { returns(SharedBills::SharedBill) }
    def find_shared_bill
      SharedBills::SharedBillPolicy.scope_for(current_user)
        .find(params[:shared_bill_id])
    end

    sig do
      params(shared_bill: SharedBills::SharedBill)
        .returns(SharedBills::Bill)
    end
    def find_bill(shared_bill)
      shared_bill.bills.find(params[:id])
    end

    sig { returns(ActionController::Parameters) }
    def bill_form_params
      params.expect(bill_form: [:period_start, :period_end, payee_amounts: {}])
    end
  end
end

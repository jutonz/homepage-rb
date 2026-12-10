# typed: strict

module SharedBills
  class PayeesController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def new
      shared_bill = find_shared_bill
      @shared_bill = T.let(shared_bill, T.nilable(SharedBills::SharedBill))
      @payee = T.let(
        authorize(shared_bill.payees.new),
        T.nilable(SharedBills::Payee)
      )
    end

    sig { void }
    def edit
      @shared_bill = find_shared_bill
      @payee = authorize(find_payee(@shared_bill))
    end

    sig { void }
    def create
      @shared_bill = find_shared_bill
      @payee = @shared_bill.payees
        .new(payee_params)
        .then { authorize(it) }

      if @payee.save
        redirect_to(
          shared_bill_path(@shared_bill),
          notice: "Payee #{@payee.name} was added."
        )
      else
        render(:new, status: :unprocessable_content)
      end
    end

    sig { void }
    def update
      @shared_bill = find_shared_bill
      @payee = authorize(find_payee(@shared_bill))

      if @payee.update(payee_params)
        redirect_to(
          shared_bill_path(@shared_bill),
          notice: "Payee #{@payee.name} was updated."
        )
      else
        render(:edit, status: :unprocessable_content)
      end
    end

    sig { void }
    def destroy
      @shared_bill = find_shared_bill
      @payee = authorize(find_payee(@shared_bill))

      @payee.destroy!

      redirect_to(
        shared_bill_path(@shared_bill),
        status: :see_other,
        notice: "Payee #{@payee.name} has been removed."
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
        .returns(SharedBills::Payee)
    end
    def find_payee(shared_bill)
      shared_bill.payees.find(params[:id])
    end

    sig { returns(ActionController::Parameters) }
    def payee_params
      params.expect(payee: [:name])
    end
  end
end

# typed: strict

module SharedBills
  class PayorsController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def new
      shared_bill = find_shared_bill
      @shared_bill = T.let(shared_bill, T.nilable(SharedBills::SharedBill))
      @payor = T.let(
        authorize(shared_bill.payors.new),
        T.nilable(SharedBills::Payor)
      )
    end

    sig { void }
    def edit
      @shared_bill = find_shared_bill
      @payor = authorize(find_payor(@shared_bill))
    end

    sig { void }
    def create
      @shared_bill = find_shared_bill
      @payor = @shared_bill.payors
        .new(payor_params)
        .then { authorize(it) }

      if @payor.save
        redirect_to(
          shared_bill_path(@shared_bill),
          notice: "Payor #{@payor.name} was added."
        )
      else
        render(:new, status: :unprocessable_content)
      end
    end

    sig { void }
    def update
      @shared_bill = find_shared_bill
      @payor = authorize(find_payor(@shared_bill))

      if @payor.update(payor_params)
        redirect_to(
          shared_bill_path(@shared_bill),
          notice: "Payor #{@payor.name} was updated."
        )
      else
        render(:edit, status: :unprocessable_content)
      end
    end

    sig { void }
    def destroy
      @shared_bill = find_shared_bill
      @payor = authorize(find_payor(@shared_bill))

      @payor.destroy!

      redirect_to(
        shared_bill_path(@shared_bill),
        status: :see_other,
        notice: "Payor #{@payor.name} was removed."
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
        .returns(SharedBills::Payor)
    end
    def find_payor(shared_bill)
      shared_bill.payors.find(params[:id])
    end

    sig { returns(ActionController::Parameters) }
    def payor_params
      params.expect(payor: [:name])
    end
  end
end

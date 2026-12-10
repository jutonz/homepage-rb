# typed: strict

class SharedBillsController < ApplicationController
  before_action :ensure_authenticated!
  after_action :verify_authorized

  sig { void }
  def index
    authorize(SharedBills::SharedBill)
    @shared_bills = T.let(
      SharedBills::SharedBillPolicy.scope_for(current_user)
        .order(created_at: :desc),
      T.nilable(ActiveRecord::Relation)
    )
  end

  PER_PAGE = 24
  sig { void }
  def show
    shared_bill = authorize(find_shared_bill)
    @shared_bill = T.let(shared_bill, T.nilable(SharedBills::SharedBill))
    @payees = T.let(
      shared_bill.payees.order(:name),
      T.nilable(ActiveRecord::Relation)
    )
    bills = T.let(
      shared_bill.bills.merge(SharedBills::Bill.with_payee_info),
      ActiveRecord::Relation
    )
    @bills = T.let(
      bills.order(period_start: :desc).page(params[:page]).per(PER_PAGE),
      T.nilable(ActiveRecord::Relation)
    )
  end

  sig { void }
  def new
    @shared_bill = authorize(current_user.shared_bills.new)
  end

  sig { void }
  def edit
    @shared_bill = authorize(find_shared_bill)
  end

  sig { void }
  def create
    @shared_bill =
      current_user.shared_bills
        .new(shared_bill_params)
        .then { authorize(it) }

    if @shared_bill.save
      redirect_to(
        shared_bill_path(@shared_bill),
        notice: "Shared bill was successfully created."
      )
    else
      render(:new, status: :unprocessable_content)
    end
  end

  sig { void }
  def update
    @shared_bill = authorize(find_shared_bill)

    if @shared_bill.update(shared_bill_params)
      redirect_to(
        shared_bill_path(@shared_bill),
        notice: "Shared bill was successfully updated."
      )
    else
      render(:edit, status: :unprocessable_content)
    end
  end

  sig { void }
  def destroy
    @shared_bill = authorize(find_shared_bill)
    @shared_bill.destroy!

    redirect_to(
      shared_bills_path,
      status: :see_other,
      notice: "Shared bill was successfully destroyed."
    )
  end

  private

  sig { returns(SharedBills::SharedBill) }
  def find_shared_bill
    SharedBills::SharedBillPolicy.scope_for(current_user)
      .find(params[:id])
  end

  sig { returns(ActionController::Parameters) }
  def shared_bill_params
    params.expect(shared_bill: [:name])
  end
end

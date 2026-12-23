class RenameSharedBillsPayeesToPayors < ActiveRecord::Migration[8.1]
  def change
    remove_foreign_key(
      :shared_bills_payee_bills,
      :shared_bills_payees,
      column: :payee_id
    )
    remove_foreign_key(
      :shared_bills_payee_bills,
      :shared_bills_bills,
      column: :bill_id
    )
    remove_foreign_key(
      :shared_bills_payees,
      :shared_bills_shared_bills,
      column: :shared_bill_id
    )
    rename_table(:shared_bills_payees, :shared_bills_payors)
    rename_table(:shared_bills_payee_bills, :shared_bills_payor_bills)
    rename_column(:shared_bills_payor_bills, :payee_id, :payor_id)
    add_foreign_key(
      :shared_bills_payors,
      :shared_bills_shared_bills,
      column: :shared_bill_id
    )
    add_foreign_key(
      :shared_bills_payor_bills,
      :shared_bills_bills,
      column: :bill_id
    )
    add_foreign_key(
      :shared_bills_payor_bills,
      :shared_bills_payors,
      column: :payor_id
    )
  end
end

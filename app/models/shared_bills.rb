# typed: strict

module SharedBills
  sig { returns(String) }
  def self.table_name_prefix = "shared_bills_"
end

# typed: strict

module SharedBills
  class PayorPolicy < UserOwnedPolicy
    Record = type_member { {fixed: SharedBills::Payor} }

    private

    sig { returns(T.nilable(User)) }
    def owner
      record.shared_bill&.user
    end
  end
end

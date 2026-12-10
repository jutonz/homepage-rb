# typed: strict

module Plants
  class InboxImagePolicy < UserOwnedPolicy
    Record = type_member { {fixed: Plants::InboxImage} }

    sig { returns(T.nilable(T::Boolean)) }
    def assign?
      user_owns_record?
    end
  end
end

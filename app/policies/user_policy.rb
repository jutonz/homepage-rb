# typed: strict

class UserPolicy < ApplicationPolicy
  Record = type_member { {fixed: User} }

  sig { returns(T.nilable(T::Boolean)) }
  def show?
    record == user
  end

  sig { returns(T.nilable(T::Boolean)) }
  def update?
    record == user
  end
end

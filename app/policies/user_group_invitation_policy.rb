# typed: strict

class UserGroupInvitationPolicy < ApplicationPolicy
  Record = type_member { {fixed: UserGroupInvitation} }

  sig { params(user: T.nilable(User)).returns(ActiveRecord::Relation) }
  def self.scope_for(user)
    return model.none if user.blank?
    model.joins(:user_group).where(user_groups: {owner: user})
  end

  sig { returns(T::Boolean) }
  def create?
    user.present? && user == record.user_group&.owner
  end

  sig { returns(T::Boolean) }
  def destroy?
    user.present? && user == record.user_group&.owner
  end

  sig { returns(T::Boolean) }
  def show?
    # Anyone can view an invitation (public link with token)
    true
  end

  sig { returns(T::Boolean) }
  def accept?
    accepting_user = user
    return false if accepting_user.nil?

    accepting_user.email.downcase == record.email
  end
end

# typed: strict

class UserGroupPolicy < UserOwnedPolicy
  Record = type_member { {fixed: UserGroup} }

  sig { params(user: T.nilable(User)).returns(ActiveRecord::Relation) }
  def self.scope_for(user)
    return model.none if user.blank?
    member_group_ids = UserGroupMembership.where(user:).select(:user_group_id)
    model.where(owner: user).or(model.where(id: member_group_ids))
  end

  sig { returns(T.nilable(T::Boolean)) }
  def show?
    user_owns_record? || user_is_member?
  end

  private

  sig { returns(T::Boolean) }
  def user_is_member?
    record.user_group_memberships.exists?(user:)
  end

  sig { returns(T.nilable(User)) }
  def owner
    record.owner
  end
end

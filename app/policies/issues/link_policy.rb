# typed: strict

module Issues
  class LinkPolicy < ApplicationPolicy
    Record = type_member { {fixed: Issues::Link} }

    sig { params(user: T.nilable(User)).returns(ActiveRecord::Relation) }
    def self.scope_for(user)
      model.joins(:source_issue).where(issues: {user:})
    end

    sig { returns(T.nilable(T::Boolean)) }
    def destroy?
      user.present? &&
        record.source_issue&.user == user &&
        record.target_issue&.user == user
    end
  end
end

# typed: strict

module Issues
  class CommentPolicy < ApplicationPolicy
    Record = type_member { {fixed: Issues::Comment} }

    sig { params(user: T.nilable(User)).returns(ActiveRecord::Relation) }
    def self.scope_for(user)
      model.joins(:issue).where(issues: {user:})
    end

    sig { returns(T.nilable(T::Boolean)) }
    def show?
      owner?
    end

    sig { returns(T.nilable(T::Boolean)) }
    def create?
      owner?
    end

    sig { returns(T.nilable(T::Boolean)) }
    def update?
      owner?
    end

    sig { returns(T.nilable(T::Boolean)) }
    def destroy?
      owner?
    end

    private

    sig { returns(T::Boolean) }
    def owner?
      user.present? && record.issue&.user == user
    end
  end
end

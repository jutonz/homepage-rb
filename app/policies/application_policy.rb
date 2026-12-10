# typed: strict
# frozen_string_literal: true

class ApplicationPolicy
  extend T::Generic

  # `record` is polymorphic — each policy authorises a different model — so
  # the type travels with the subclass rather than being fixed here. Every
  # subclass pins it with `Record = type_member { {fixed: SomeModel} }`,
  # which is what makes a typo'd call on `record` a type error inside that
  # subclass.
  Record = type_member

  sig { returns(T.nilable(User)) }
  attr_reader :user

  sig { returns(Record) }
  attr_reader :record

  # Override this where a policy's name does not name its model. Do not
  # make the derivation smarter — that changes what every other policy
  # resolves to.
  sig { returns(T.class_of(ActiveRecord::Base)) }
  def self.model
    name.delete_suffix("Policy").constantize
  end

  sig { params(user: T.nilable(User)).returns(ActiveRecord::Relation) }
  def self.scope_for(user)
    raise NoMethodError, "You must define .scope_for in #{self}"
  end

  sig { params(user: T.nilable(User), record: Record).void }
  def initialize(user, record)
    @user = user
    @record = record
  end

  sig { returns(T.nilable(T::Boolean)) }
  def index?
    false
  end

  sig { returns(T.nilable(T::Boolean)) }
  def show?
    false
  end

  sig { returns(T.nilable(T::Boolean)) }
  def create?
    false
  end

  sig { returns(T.nilable(T::Boolean)) }
  def new?
    create?
  end

  sig { returns(T.nilable(T::Boolean)) }
  def update?
    false
  end

  sig { returns(T.nilable(T::Boolean)) }
  def edit?
    update?
  end

  sig { returns(T.nilable(T::Boolean)) }
  def destroy?
    false
  end
end

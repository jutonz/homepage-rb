# typed: strict

module Issues
  class ParentParamQuery
    extend T::Sig

    NOT_FOUND = "Parent not found"
    MALFORMED = "Parent must be an Issue identifier"

    class Result < T::Struct
      const :change, T::Boolean
      const :parent, T.nilable(::Issue)
      const :errors, T::Array[String]
    end

    sig do
      params(issues: ActiveRecord::Relation, value: T.untyped)
        .returns(Result)
    end
    def self.call(issues:, value:)
      case value
      when nil then result(change: false)
      when "" then result(change: true)
      when String then find_parent(issues, value)
      else result(change: false, errors: [MALFORMED])
      end
    end

    sig do
      params(issues: ActiveRecord::Relation, identifier: String)
        .returns(Result)
    end
    def self.find_parent(issues, identifier)
      parent = IdentifierQuery.call(issues:, identifier:)
      result(change: true, parent:)
    rescue ActiveRecord::RecordNotFound
      result(change: false, errors: [NOT_FOUND])
    end

    sig do
      params(
        change: T::Boolean,
        parent: T.nilable(::Issue),
        errors: T::Array[String]
      ).returns(Result)
    end
    def self.result(change:, parent: nil, errors: [])
      Result.new(change:, parent:, errors:)
    end
    private_class_method :result, :find_parent
  end
end

# typed: strict

module Issues
  class IssueParamQuery
    DATABASE_ID = /\A[0-9]+\z/

    sig do
      params(issues: ActiveRecord::Relation, param: String).returns(Issue)
    end
    def self.call(issues:, param:)
      return issues.find(param) if DATABASE_ID.match?(param)

      Issues::IdentifierQuery.call(issues:, identifier: param)
    end
  end
end

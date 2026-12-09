# typed: strict

module Issues
  class ParentCandidatesQuery
    extend T::Sig

    sig do
      params(issues: ActiveRecord::Relation, issue: ::Issue)
        .returns(ActiveRecord::Relation)
    end
    def self.call(issues:, issue:)
      issues
        .where(project_id: issue.project_id)
        .where.not(status: ::Issue::CLOSED_STATUSES)
        .where.not(id: DescendantsQuery.call(issue:).select(:id))
    end
  end
end

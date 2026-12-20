# typed: strict

module Issues
  class LinkCandidatesQuery
    extend T::Sig

    sig do
      params(issues: ActiveRecord::Relation, issue: ::Issue, type: String)
        .returns(ActiveRecord::Relation)
    end
    def self.call(issues:, issue:, type:)
      link_type, = Issues::Link::SPELLINGS.find { it.last.include?(type) }
      linked = Issues::Link.touching(issue).where(link_type:)
      issues
        .where.not(id: issue.id)
        .where.not(id: linked.select(:source_issue_id))
        .where.not(id: linked.select(:target_issue_id))
    end
  end
end

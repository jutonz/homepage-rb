# typed: strict

module Issues
  class OpenBlockersQuery
    BLOCKED_ID = "blocked_issue_id"

    JOINS = T.let(<<~SQL.squish, String)
      JOIN issues_links ON issues_links.source_issue_id = issues.id
      JOIN issues blocked ON blocked.id = issues_links.target_issue_id
        AND blocked.project_id = issues.project_id
    SQL

    sig do
      params(issues: T::Enumerable[Issue])
        .returns(T::Hash[Integer, T::Array[Issue]])
    end
    def self.call(issues:)
      ids = issues
        .map(&:id) # mutineer:disable-line collection_method -- quoted as id
      closed = Issue::CLOSED_STATUSES.map { Issue.statuses.fetch(it) }
      Issue
        .joins(JOINS)
        .select("issues.*", "blocked.id AS #{BLOCKED_ID}")
        .where(issues_links: {link_type: Issues::Link.link_types[:blocks]})
        .where("blocked.id IN (:ids)", ids:)
        .where("blocked.status NOT IN (:closed)", closed:)
        .where.not(status: Issue::CLOSED_STATUSES)
        .preload(:project)
        .order(:number, :id)
        .group_by { T.cast(it.read_attribute(BLOCKED_ID), Integer) }
    end
  end
end

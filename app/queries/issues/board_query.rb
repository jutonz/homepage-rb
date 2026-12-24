# typed: strict

module Issues
  class BoardQuery
    PER_PAGE = 50
    RANK = "board_rank"

    class Result < T::Struct
      const :issues, T::Array[Issue]
      const :cursors, T::Hash[String, Integer]
    end

    Scope = T.type_alias { T.all(ActiveRecord::Relation, T::Enumerable[Issue]) }

    sig { params(issues: Scope).returns(Result) }
    def self.call(issues:)
      ranked = issues.select(
        "issues.*",
        "ROW_NUMBER() OVER (PARTITION BY issues.status " \
          "ORDER BY issues.position) AS #{RANK}"
      )
      closed = Issue::CLOSED_STATUSES.map { Issue.statuses.fetch(it) }
      rows = Issue.from(ranked, :issues)
        .where(
          "issues.status NOT IN (:closed) OR #{RANK} <= :limit",
          closed:, limit: PER_PAGE + 1
        )
        .preload(:project, :labels)
        .to_a
      paged(rows)
    end

    sig do
      params(issues: Scope, status: String, after: T.nilable(Integer))
        .returns(Result)
    end
    def self.page(issues:, status:, after:)
      scope = issues.where(status:)
      scope = scope.where("issues.position > ?", after) unless after.nil?
      rows = scope
        .preload(:project, :labels)
        .order(:position)
        .limit(PER_PAGE + 1)
        .to_a
      paged(rows)
    end

    sig { params(rows: T::Array[Issue]).returns(Result) }
    def self.paged(rows)
      cursors = T.let({}, T::Hash[String, Integer])
      ordered = rows.sort_by(&:position)
      kept = ordered.group_by(&:status).flat_map do |status, group|
        next group unless Issue::CLOSED_STATUSES.include?(status)
        next group if group.size <= PER_PAGE

        page = group.first(PER_PAGE)
        cursors[status] = T.must(page.last).position
        page
      end
      Result.new(issues: kept.sort_by(&:position), cursors:)
    end
    private_class_method :paged
  end
end

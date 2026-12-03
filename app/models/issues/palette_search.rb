# typed: strict

module Issues
  class PaletteSearch
    ISSUE_LIMIT = 8
    PROJECT_LIMIT = 5
    IDENTIFIER_SQL = "CONCAT(issues_projects.key, '-', issues.number)"

    sig do
      params(
        issues: ActiveRecord::Relation,
        projects: ActiveRecord::Relation,
        query: T.nilable(String)
      ).void
    end
    def initialize(issues:, projects:, query:)
      @issues_scope = issues
      @projects_scope = projects
      @query = T.let(query.to_s.strip, String)
    end

    sig { returns(String) }
    attr_reader :query

    sig { returns(T::Array[Issue]) }
    def issues
      return [] if query.empty?

      @issues_scope
        .joins(:project)
        .includes(:project)
        .where(
          "#{IDENTIFIER_SQL} ILIKE :like OR issues.title ILIKE :like",
          like:
        )
        .order(exact_identifier_first, created_at: :desc)
        .limit(ISSUE_LIMIT)
        .to_a
    end

    sig { returns(T::Array[Issues::Project]) }
    def projects
      return [] if query.empty?

      @projects_scope
        .where("name ILIKE :like OR key ILIKE :like", like:)
        .order(:name)
        .limit(PROJECT_LIMIT)
        .to_a
    end

    private

    sig { returns(String) }
    def like
      "%#{ActiveRecord::Base.sanitize_sql_like(query)}%"
    end

    sig { returns(Arel::Nodes::SqlLiteral) }
    def exact_identifier_first
      Arel.sql(
        ActiveRecord::Base.sanitize_sql_array(
          ["LOWER(#{IDENTIFIER_SQL}) = LOWER(?) DESC", query]
        )
      )
    end
  end
end

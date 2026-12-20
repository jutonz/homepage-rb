# typed: strict

module Issues
  class OpenIssueSearchQuery
    LIMIT = 8

    sig do
      params(
        issues: ActiveRecord::Relation,
        projects: ActiveRecord::Relation,
        query: T.nilable(String)
      ).returns(ActiveRecord::Relation)
    end
    def self.call(issues:, projects:, query:)
      new(issues:, projects:, query:).call
    end

    sig do
      params(
        issues: ActiveRecord::Relation,
        projects: ActiveRecord::Relation,
        query: T.nilable(String)
      ).void
    end
    def initialize(issues:, projects:, query:)
      @issues = issues
      @projects = projects
      @text = T.let(query.to_s.strip, String)
    end

    sig { returns(ActiveRecord::Relation) }
    def call
      open_issues = ListQuery.call(
        issues: @issues,
        projects: @projects,
        labels: Label.none,
        label_names: nil,
        project_key: nil,
        status: nil,
        all: false,
        search: @text
      ).unscope(:preload).preload(:project).limit(LIMIT)
      return open_issues.reorder(updated_at: :desc, id: :desc) if @text.empty?

      open_issues.reorder(exact_identifier_first, created_at: :desc, id: :desc)
    end

    private

    sig { returns(Arel::Nodes::SqlLiteral) }
    def exact_identifier_first
      Arel.sql(
        ActiveRecord::Base.sanitize_sql_array(
          ["LOWER(#{::Issue::IDENTIFIER_SQL}) = LOWER(?) DESC", @text]
        )
      )
    end
  end
end

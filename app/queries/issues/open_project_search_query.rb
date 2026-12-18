# typed: strict

module Issues
  class OpenProjectSearchQuery
    sig do
      params(
        projects: ActiveRecord::Relation,
        query: T.nilable(String)
      ).returns(ActiveRecord::Relation)
    end
    def self.call(projects:, query:)
      new(projects:, query:).call
    end

    sig do
      params(
        projects: ActiveRecord::Relation,
        query: T.nilable(String)
      ).void
    end
    def initialize(projects:, query:)
      @projects = projects
      @text = T.let(query.to_s.strip, String)
    end

    sig { returns(ActiveRecord::Relation) }
    def call
      @projects
        .reorder(Arel.sql("LOWER(issues_projects.key)"))
        .where(
          "issues_projects.key ILIKE :like OR issues_projects.name ILIKE :like",
          like:
        )
    end

    private

    sig { returns(String) }
    def like
      "%#{ActiveRecord::Base.sanitize_sql_like(@text)}%"
    end
  end
end

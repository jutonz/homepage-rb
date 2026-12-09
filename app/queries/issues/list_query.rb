# typed: strict

module Issues
  class ListQuery
    extend T::Sig

    class UnknownStatus < StandardError
      extend T::Sig

      sig { params(field: String).void }
      def initialize(field)
        super(
          "Unknown status #{field.inspect}; " \
          "use one of #{::Issue.statuses.keys.join(", ")}"
        )
      end
    end

    sig do
      params(
        issues: ActiveRecord::Relation,
        projects: ActiveRecord::Relation,
        project_key: T.nilable(String),
        status: T.nilable(String),
        all: T::Boolean,
        search: T.nilable(String)
      ).returns(ActiveRecord::Relation)
    end
    def self.call(issues:, projects:, project_key:, status:, all:, search:)
      new(issues:, projects:, project_key:, status:, all:, search:).call
    end

    sig do
      params(
        issues: ActiveRecord::Relation,
        projects: ActiveRecord::Relation,
        project_key: T.nilable(String),
        status: T.nilable(String),
        all: T::Boolean,
        search: T.nilable(String)
      ).void
    end
    def initialize(issues:, projects:, project_key:, status:, all:, search:)
      @issues = issues
      @projects = projects
      @project_key = project_key
      @status = status
      @all = all
      @search = search
    end

    sig { returns(ActiveRecord::Relation) }
    def call
      filter_search(filter_status(filter_project(@issues)))
        .preload(:project, :labels, parent: :project)
        .order(created_at: :desc, id: :desc)
    end

    private

    sig do
      params(issues: ActiveRecord::Relation)
        .returns(ActiveRecord::Relation)
    end
    def filter_project(issues)
      key = @project_key
      return issues if key.nil?

      issues.where(
        project: ProjectKeyQuery.call(projects: @projects, key:)
      )
    end

    sig do
      params(issues: ActiveRecord::Relation)
        .returns(ActiveRecord::Relation)
    end
    def filter_status(issues)
      status = @status
      if status.nil?
        return issues if @all
        return issues.where.not(status: ::Issue::CLOSED_STATUSES)
      end

      fields = status.split(",", -1)
      fields = [""] if fields.empty?
      bad = fields.find { |field| !::Issue.statuses.key?(field) }
      raise(UnknownStatus.new(bad)) unless bad.nil?

      issues.where(status: fields)
    end

    sig do
      params(issues: ActiveRecord::Relation)
        .returns(ActiveRecord::Relation)
    end
    def filter_search(issues)
      text = @search.to_s.strip
      return issues if text.empty?

      issues.joins(:project).where(
        "#{::Issue::IDENTIFIER_SQL} ILIKE :like OR " \
        "issues.title ILIKE :like OR issues.description ILIKE :like",
        like: "%#{ActiveRecord::Base.sanitize_sql_like(text)}%"
      )
    end
  end
end

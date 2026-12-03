# typed: strict

module Issues
  class ListQuery
    extend T::Sig

    class UnknownProject < StandardError
      extend T::Sig

      sig { void }
      def initialize
        super("Project not found")
      end
    end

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
        all: T::Boolean
      ).returns(ActiveRecord::Relation)
    end
    def self.call(issues:, projects:, project_key:, status:, all:)
      new(issues:, projects:, project_key:, status:, all:).call
    end

    sig do
      params(
        issues: ActiveRecord::Relation,
        projects: ActiveRecord::Relation,
        project_key: T.nilable(String),
        status: T.nilable(String),
        all: T::Boolean
      ).void
    end
    def initialize(issues:, projects:, project_key:, status:, all:)
      @issues = issues
      @projects = projects
      @project_key = project_key
      @status = status
      @all = all
    end

    sig { returns(ActiveRecord::Relation) }
    def call
      filter_status(filter_project(@issues))
        .includes(:project)
        .with_rich_text_description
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

      project = @projects.find_by("lower(key) = lower(?)", key)
      raise(UnknownProject) if project.nil?

      issues.where(project:)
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
  end
end

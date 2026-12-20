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

    class InvalidLabels < StandardError
      extend T::Sig

      sig { params(errors: T::Array[String]).void }
      def initialize(errors)
        super(errors.join("; "))
      end
    end

    sig do
      params(
        issues: ActiveRecord::Relation,
        projects: ActiveRecord::Relation,
        labels: ActiveRecord::Relation,
        label_names: T.untyped,
        project_key: T.nilable(String),
        status: T.nilable(String),
        all: T::Boolean,
        search: T.nilable(String)
      ).returns(ActiveRecord::Relation)
    end
    def self.call(
      issues:, projects:, labels:, label_names:, project_key:, status:,
      all:, search:
    )
      new(
        issues:, projects:, labels:, label_names:, project_key:, status:,
        all:, search:
      ).call
    end

    sig do
      params(
        issues: ActiveRecord::Relation,
        projects: ActiveRecord::Relation,
        labels: ActiveRecord::Relation,
        label_names: T.untyped,
        project_key: T.nilable(String),
        status: T.nilable(String),
        all: T::Boolean,
        search: T.nilable(String)
      ).void
    end
    def initialize(
      issues:, projects:, labels:, label_names:, project_key:, status:,
      all:, search:
    )
      @issues = issues
      @projects = projects
      @labels = labels
      @label_names = label_names
      @project_key = project_key
      @status = status
      @all = all
      @search = search
    end

    sig { returns(ActiveRecord::Relation) }
    def call
      filter_labels(filter_search(filter_status(filter_project(@issues))))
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

    sig do
      params(issues: ActiveRecord::Relation)
        .returns(ActiveRecord::Relation)
    end
    def filter_labels(issues)
      return issues if @label_names.nil?

      result = LabelNamesQuery.call(labels: @labels, names: @label_names)
      raise(InvalidLabels.new(result.errors)) unless result.errors.empty?
      return issues if result.labels.empty?

      issues.where(
        id: IssueLabel
          .where(label: result.labels)
          .group(:issue_id)
          .having("COUNT(DISTINCT label_id) = ?", result.labels.size)
          .select(:issue_id)
      )
    end
  end
end

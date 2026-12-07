# typed: strict

module Issues
  class CreateAttributes
    extend T::Sig

    sig do
      params(
        projects: ActiveRecord::Relation,
        project: T.untyped,
        title: T.untyped,
        status: T.untyped,
        description: T.untyped
      ).returns(T::Hash[Symbol, T.untyped])
    end
    def self.call(projects:, project:, title:, status:, description:)
      {
        project: find_project(projects, text(project)),
        title: text(title),
        status: status_key(text(status)),
        description: text(description)
      }.compact
    end

    sig { params(value: T.untyped).returns(T.nilable(String)) }
    def self.text(value)
      return nil if value.nil?

      value.is_a?(String) ? value : ""
    end
    private_class_method :text

    sig { params(status: T.nilable(String)).returns(T.nilable(String)) }
    def self.status_key(status)
      return status if status.nil? || ::Issue.statuses.key?(status)

      ""
    end
    private_class_method :status_key

    sig do
      params(projects: ActiveRecord::Relation, key: T.nilable(String))
        .returns(T.nilable(Issues::Project))
    end
    def self.find_project(projects, key)
      return nil if key.blank?

      ProjectKeyQuery.call(projects:, key:)
    end
    private_class_method :find_project
  end
end

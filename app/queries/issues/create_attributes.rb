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
        project: find_project(projects, AttributeCoercion.text(project)),
        title: AttributeCoercion.text(title),
        status: AttributeCoercion.status(status),
        description: AttributeCoercion.text(description)
      }.compact
    end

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

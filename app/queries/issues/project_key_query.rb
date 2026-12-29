# typed: strict

module Issues
  class ProjectKeyQuery
    extend T::Sig

    class UnknownProject < StandardError
      extend T::Sig

      sig { void }
      def initialize
        super("Project not found")
      end
    end

    sig do
      params(projects: ActiveRecord::Relation, key: String)
        .returns(Issues::Project)
    end
    def self.call(projects:, key:)
      project = find_by(projects:, key:)
      raise(UnknownProject) if project.nil?

      project
    end

    sig do
      params(projects: ActiveRecord::Relation, key: String)
        .returns(T.nilable(Issues::Project))
    end
    def self.find_by(projects:, key:)
      projects.find_by("lower(key) = lower(?)", key)
    end
  end
end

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
      project = projects.find_by("lower(key) = lower(?)", key)
      raise(UnknownProject) if project.nil?

      project
    end
  end
end

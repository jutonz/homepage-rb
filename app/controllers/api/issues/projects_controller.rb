# typed: strict

module Api
  module Issues
    class ProjectsController < BaseController
      before_action :ensure_authenticated!
      after_action :verify_authorized

      sig { void }
      def index
        authorize(::Issues::Project)
        projects = ::Issues::ProjectPolicy.scope_for(current_user)
          .order(:name)
        render(json: {projects: projects.map { |project| entry(project) }})
      end

      private

      sig do
        params(project: ::Issues::Project)
          .returns(T::Hash[Symbol, T.untyped])
      end
      def entry(project)
        {key: project.key, name: project.name}
      end
    end
  end
end

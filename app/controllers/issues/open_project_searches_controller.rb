# typed: strict

module Issues
  class OpenProjectSearchesController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def show
      authorize(Issues::Project, :index?)
      param = params[:query]
      query = param.is_a?(String) ? param : nil
      projects = Issues::OpenProjectSearchQuery.call(
        projects: Issues::ProjectPolicy.scope_for(current_user),
        query:
      )

      render(
        Issues::OpenProjectResultsComponent.new(projects:, query:),
        layout: false
      )
    end
  end
end

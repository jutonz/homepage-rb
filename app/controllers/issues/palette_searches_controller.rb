# typed: strict

module Issues
  class PaletteSearchesController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def show
      authorize(Issue, :index?)
      search = Issues::PaletteSearch.new(
        issues: IssuePolicy.scope_for(current_user),
        projects: Issues::ProjectPolicy.scope_for(current_user),
        query: params[:query]
      )

      render(Issues::PaletteResultsComponent.new(search:), layout: false)
    end
  end
end

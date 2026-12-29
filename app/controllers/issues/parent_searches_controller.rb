# typed: strict

module Issues
  class ParentSearchesController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def show
      issue = authorize(path_lookup.issue, :show?)
      query = params[:query].to_s
      search = Issues::PaletteSearch.new(
        issues: Issues::ParentCandidatesQuery.call(
          issues: IssuePolicy.scope_for(current_user), issue:
        ),
        projects: Issues::Project.none,
        query:
      )

      render(
        Issues::ParentSearchResultsComponent.new(
          issue:, issues: search.issues, query:
        ),
        layout: false
      )
    end

    private

    sig { returns(Issues::PathLookup) }
    def path_lookup
      Issues::PathLookup.new(request:, user: current_user)
    end
  end
end

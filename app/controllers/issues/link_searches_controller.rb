# typed: strict

module Issues
  class LinkSearchesController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def show
      issue = authorize(
        IssuePolicy.scope_for(current_user).find(params[:issue_id]),
        :show?
      )
      query = params[:query].to_s
      type = params[:type].to_s
      search = Issues::PaletteSearch.new(
        issues: Issues::LinkCandidatesQuery.call(
          issues: IssuePolicy.scope_for(current_user), issue:, type:
        ),
        projects: Issues::Project.none,
        query:
      )

      render(
        Issues::LinkSearchResultsComponent.new(
          issue:, issues: search.issues, type:, query:
        ),
        layout: false
      )
    end
  end
end

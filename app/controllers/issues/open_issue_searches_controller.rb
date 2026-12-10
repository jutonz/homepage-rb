# typed: strict

module Issues
  class OpenIssueSearchesController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def show
      authorize(Issue, :index?)
      param = params[:query]
      query = param.is_a?(String) ? param : nil
      issues = Issues::OpenIssueSearchQuery.call(
        issues: IssuePolicy.scope_for(current_user),
        projects: Issues::ProjectPolicy.scope_for(current_user),
        query:
      )

      render(
        Issues::OpenIssueResultsComponent.new(issues:, query:),
        layout: false
      )
    end
  end
end

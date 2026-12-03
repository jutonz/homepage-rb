# typed: true

module Api
  class IssuesController < BaseController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    rescue_from(ActiveRecord::RecordNotFound) do
      render(json: {error: "Issue not found"}, status: :not_found)
    end

    def show
      issue = authorize(
        ::Issues::IdentifierQuery.call(
          issues: IssuePolicy.scope_for(current_user),
          identifier: params[:identifier]
        )
      )
      render(json: {issue: entry(issue)})
    end

    private

    def entry(issue)
      description = issue.description
      {
        identifier: issue.identifier,
        title: issue.title,
        status: issue.status,
        project_key: issue.project.key,
        pr_url: issue.pr_url,
        description: description.body&.to_html.to_s,
        description_text: description.to_plain_text
      }
    end
  end
end

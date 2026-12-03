# typed: true

module Api
  class IssuesController < BaseController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    rescue_from(ActiveRecord::RecordNotFound) do
      render(json: {error: "Issue not found"}, status: :not_found)
    end

    rescue_from(::Issues::ListQuery::UnknownProject) do |error|
      render(json: {error: error.message}, status: :not_found)
    end

    rescue_from(::Issues::ListQuery::UnknownStatus) do |error|
      render(json: {error: error.message}, status: :unprocessable_entity)
    end

    def index
      authorize(Issue)
      issues = ::Issues::ListQuery.call(
        issues: IssuePolicy.scope_for(current_user),
        projects: ::Issues::ProjectPolicy.scope_for(current_user),
        project_key: string_param(:project),
        status: string_param(:status),
        all: params[:all] == "true"
      )
      render(json: {issues: issues.map { |issue| entry(issue) }})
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

    def string_param(name)
      value = params[name]
      return nil if value.nil?
      value.is_a?(String) ? value : ""
    end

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

# typed: strict

module Issues
  class BoardColumnsController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def show
      project = authorize(find_project, :show?)
      status = params.expect(:status).to_s
      raise(ActiveRecord::RecordNotFound) unless closed_status?(status)

      issues = IssuePolicy.scope_for(current_user).where(project:)
      result = Issues::BoardQuery.page(
        issues:, status:, after: cursor_position(issues)
      )
      render(
        Issues::BoardPageComponent.new(
          project:, status:, issues: result.issues,
          cursor: result.cursors[status],
          blockers: Issues::OpenBlockersQuery.call(issues: result.issues),
          sub_issues: Issues::SubIssuesQuery.call(issues: result.issues)
        ),
        layout: false
      )
    end

    private

    sig { returns(Issues::PathLookup) }
    def path_lookup
      Issues::PathLookup.new(request:, user: current_user)
    end

    sig { returns(Issues::Project) }
    def find_project
      path_lookup.project
    end

    sig { params(status: String).returns(T::Boolean) }
    def closed_status?(status)
      Issue::CLOSED_STATUSES.include?(status)
    end

    sig do
      params(issues: T.all(ActiveRecord::Relation, T::Enumerable[Issue]))
        .returns(T.nilable(Integer))
    end
    def cursor_position(issues)
      last_card_position(issues) || Integer(params[:after], exception: false)
    end

    sig do
      params(issues: T.all(ActiveRecord::Relation, T::Enumerable[Issue]))
        .returns(T.nilable(Integer))
    end
    def last_card_position(issues)
      issues.where(id: params[:after_id]).pick(:position)
    end
  end
end

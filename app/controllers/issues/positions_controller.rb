# typed: strict

module Issues
  class PositionsController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def update
      issue = authorize(scope.find(params[:issue_id]), :update?)
      target = scope.find(params.expect(:target_id))

      if issue.reposition(target:, side: params.expect(:side))
        head(:no_content)
      else
        head(:unprocessable_content)
      end
    end

    private

    sig { returns(T.all(ActiveRecord::Relation, T::Enumerable[Issue])) }
    def scope
      IssuePolicy.scope_for(current_user)
    end
  end
end

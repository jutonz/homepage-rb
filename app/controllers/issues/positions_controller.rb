# typed: strict

module Issues
  class PositionsController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def update
      issue = authorize(path_lookup.issue, :update?)
      recorder = Issues::ActivityRecorder.new
      if moved?(issue, recorder)
        Issues::Broadcaster.issue_changed(issue, entries: recorder.entries)
        head(:no_content)
      else
        head(:unprocessable_content)
      end
    end

    private

    sig do
      params(issue: Issue, recorder: Issues::ActivityRecorder)
        .returns(T::Boolean)
    end
    def moved?(issue, recorder)
      status = params.expect(:status) if params.key?(:status)
      if status && !params.key?(:target_id) && !params.key?(:side)
        return recorder.save(issue) { issue.update(status:) }
      end

      target = scope.find(params.expect(:target_id))
      side = params.expect(:side)
      recorder.save(issue) { issue.reposition(target:, side:, status:) }
    end

    sig { returns(Issues::PathLookup) }
    def path_lookup
      Issues::PathLookup.new(request:, user: current_user)
    end

    sig { returns(T.all(ActiveRecord::Relation, T::Enumerable[Issue])) }
    def scope
      IssuePolicy.scope_for(current_user)
    end
  end
end

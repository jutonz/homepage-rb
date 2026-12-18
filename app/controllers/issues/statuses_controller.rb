# typed: strict

module Issues
  class StatusesController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    FAILURE = "The status did not change."

    sig { void }
    def update
      issue = authorize(find_issue, :update?)
      status = params.expect(:status).to_s
      if change_status(issue, status)
        Issues::Broadcaster.issue_changed(issue)
        redirect_to(issue_path(issue), status: :see_other)
      else
        redirect_to(issue_path(issue), status: :see_other, alert: FAILURE)
      end
    end

    private

    sig { params(issue: Issue, status: String).returns(T::Boolean) }
    def change_status(issue, status)
      Issue.statuses.key?(status) && record_change(issue, status)
    rescue ActiveRecord::RecordInvalid
      false # mutineer:disable-line return_nil -- mutineer skips the sig
    end

    sig { params(issue: Issue, status: String).returns(T::Boolean) }
    def record_change(issue, status)
      Issues::ActivityRecorder.new.save(issue) { issue.update(status:) }
    end

    sig { returns(Issue) }
    def find_issue
      IssuePolicy.scope_for(current_user).find(params[:issue_id])
    end
  end
end

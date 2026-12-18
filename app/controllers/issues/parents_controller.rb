# typed: strict

module Issues
  class ParentsController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def update
      issue = authorize(find_issue, :update?)
      parent = IssuePolicy.scope_for(current_user)
        .find_by(id: params[:parent_id])
      return refuse(issue, "Parent not found") if parent.nil?

      issue.parent = parent
      save_parent(issue)
    end

    sig { void }
    def destroy
      issue = authorize(find_issue, :update?)
      issue.parent = nil
      save_parent(issue)
    end

    private

    sig { params(issue: Issue).void }
    def save_parent(issue)
      saved = Issues::ActivityRecorder.new.save(issue) do
        issue.save_with_number
      end
      if saved
        Issues::Broadcaster.issue_changed(issue)
        redirect_to(issue_path(issue), status: :see_other)
      else
        refuse(issue, issue.errors.full_messages.to_sentence)
      end
    end

    sig { params(issue: Issue, message: String).void }
    def refuse(issue, message)
      redirect_to(issue_path(issue), status: :see_other, alert: message)
    end

    sig { returns(Issue) }
    def find_issue
      IssuePolicy.scope_for(current_user).find(params[:issue_id])
    end
  end
end

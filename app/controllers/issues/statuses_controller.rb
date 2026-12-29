# typed: strict

module Issues
  class StatusesController < Issues::RefusingController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    FAILURE = "The status did not change."

    sig { void }
    def update
      issue = authorize(find_issue, :update?)
      status = params.expect(:status).to_s
      recorder = Issues::ActivityRecorder.new
      if change_status(issue, status, recorder)
        Issues::Broadcaster.issue_changed(issue, entries: recorder.entries)
        respond_to do |format|
          format.turbo_stream { head(:no_content) }
          format.html do
            redirect_to(issue_path(issue), status: :see_other)
          end
        end
      else
        refuse_change(issue, FAILURE)
      end
    end

    private

    sig do
      params(
        issue: Issue, status: String, recorder: Issues::ActivityRecorder
      ).returns(T::Boolean)
    end
    def change_status(issue, status, recorder)
      Issue.statuses.key?(status) && recorder.save(issue) do
        issue.status = status
        issue.save_with_number
      end
    rescue ActiveRecord::RecordInvalid
      false # mutineer:disable-line return_nil -- mutineer skips the sig
    end

    sig { returns(Issues::PathLookup) }
    def path_lookup
      Issues::PathLookup.new(request:, user: current_user)
    end

    sig { returns(Issue) }
    def find_issue
      path_lookup.issue
    end
  end
end

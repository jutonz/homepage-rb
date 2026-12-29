# typed: strict

module Issues
  class ParentsController < Issues::RefusingController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def update
      issue = authorize(find_issue, :update?)
      parent = IssuePolicy.scope_for(current_user)
        .find_by(id: params[:parent_id])
      return refuse_change(issue, "Parent not found") if parent.nil?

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
      recorder = Issues::ActivityRecorder.new
      saved = recorder.save(issue) { issue.save_with_number }
      if saved
        Issues::Broadcaster.issue_changed(issue, entries: recorder.entries)
        respond_to do |format|
          format.turbo_stream { head(:no_content) }
          format.html do
            redirect_to(issue_path(issue), status: :see_other)
          end
        end
      else
        refuse_change(issue, issue.errors.full_messages.to_sentence)
      end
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

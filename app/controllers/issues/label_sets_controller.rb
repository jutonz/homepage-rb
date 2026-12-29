# typed: strict

module Issues
  class LabelSetsController < Issues::RefusingController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    FAILURE = "The Labels did not change."

    sig { void }
    def update
      issue = authorize(find_issue, :update?)
      recorder = Issues::ActivityRecorder.new
      saved = recorder.save(issue) do
        issue.save_with_labels(selected_labels)
      end

      if saved
        Issues::Broadcaster.issue_changed(issue, entries: recorder.entries)
        respond_to do |format|
          format.turbo_stream do
            render(turbo_stream: stream_for(issue))
          end
          format.html { redirect_to(issue_path(issue), status: :see_other) }
        end
      else
        refuse_change(
          issue,
          FAILURE,
          streams: [menu_form_stream(issue)]
        )
      end
    end

    private

    sig { params(issue: Issue).returns(String) }
    def stream_for(issue)
      turbo_stream.replace(
        Issues::AttachedLabelsComponent::ID,
        Issues::AttachedLabelsComponent.new(labels: issue.labels.reload.to_a)
      )
    end

    sig { params(issue: Issue).returns(T.untyped) }
    def menu_form_stream(issue)
      turbo_stream.replace(
        Issues::LabelMenuFormComponent.form_id(issue),
        Issues::LabelMenuFormComponent.new(
          issue:,
          attached: issue.labels.reload.to_a
        )
      )
    end

    sig { returns(Issues::PathLookup) }
    def path_lookup
      Issues::PathLookup.new(request:, user: current_user)
    end

    sig { returns(Issue) }
    def find_issue
      path_lookup.issue
    end

    sig { returns(ActiveRecord::Relation) }
    def selected_labels
      Issues::LabelPolicy.scope_for(current_user)
        .where(id: Array(params[:label_ids]))
    end
  end
end

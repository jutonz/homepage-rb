# typed: strict

module Issues
  class LinksController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def create
      issue = authorize(find_issue, :update?)
      @issue = T.let(issue, T.nilable(Issue))
      recorder = Issues::ActivityRecorder.new
      form = Issues::LinkForm.new(
        issue:,
        type: link_params[:type],
        other_issue: IssuePolicy.scope_for(current_user)
          .find_by(id: link_params[:issue_id]),
        recorder:
      )

      if form.save
        Issues::Broadcaster.link_changed(
          issue, T.must(form.other_issue), entries: recorder.entries
        )
        respond_with_links(issue)
      else
        flash.now[:alert] = form.errors.full_messages.to_sentence
        render(
          "issues/show",
          layout: "issues",
          formats: [:html],
          status: :unprocessable_content
        )
      end
    end

    sig { void }
    def destroy
      issue = find_issue
      link = authorize(
        Issues::LinkPolicy.scope_for(current_user)
          .touching(issue)
          .find(params[:id])
      )
      recorder = Issues::ActivityRecorder.new
      recorder.remove_link(link)
      Issues::Broadcaster.link_changed(
        T.must(link.source_issue),
        T.must(link.target_issue),
        entries: recorder.entries
      )

      respond_with_links(issue)
    end

    private

    sig { params(issue: Issue).void }
    def respond_with_links(issue)
      respond_to do |format|
        format.turbo_stream do
          render(turbo_stream: [
            turbo_stream.replace(
              Issues::LinksComponent::ID,
              Issues::LinksComponent.new(issue:)
            ),
            turbo_stream.replace(
              Issues::PropertiesPanelComponent::ID,
              Issues::PropertiesPanelComponent.new(issue:)
            ),
            turbo_stream.replace(
              Issues::TimelineComponent::ID,
              Issues::TimelineComponent.new(issue:)
            )
          ])
        end
        format.html { redirect_to(issue_path(issue), status: :see_other) }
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

    sig { returns(ActionController::Parameters) }
    def link_params
      params.expect(link: %i[type issue_id])
    end
  end
end

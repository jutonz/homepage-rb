# typed: strict

module Api
  module Issues
    class LinksController < BaseController
      before_action :ensure_authenticated!
      after_action :verify_authorized

      rescue_from(ActiveRecord::RecordNotFound) do
        render(json: {error: "Issue not found"}, status: :not_found)
      end

      sig { void }
      def show
        issue = authorize(find_issue, :show?)
        results = ::Issues::LinksQuery.call(issue:)

        links = results.map do
          LinkEntry.call(type: it.type, other_issue: it.other_issue)
        end

        render(json: {links:})
      end

      sig { void }
      def create
        issue = authorize(find_issue, :update?)
        form = link_form(issue)

        if form.save
          ::Issues::Broadcaster.link_changed(
            issue,
            T.must(form.other_issue),
            entries: activity_recorder.entries
          )
          render(
            json: {link: LinkEntry.call(
              type: T.must(form.type), other_issue: T.must(form.other_issue)
            )},
            status: :created
          )
        else
          render_errors(form)
        end
      end

      sig { void }
      def destroy
        issue = authorize(find_issue, :update?)
        form = link_form(issue)
        return render_errors(form) unless form.valid?

        link = form.existing_link
        if link.nil?
          return render(
            json: {error: "Link not found"}, status: :not_found
          )
        end

        activity_recorder.remove_link(link)
        ::Issues::Broadcaster.link_changed(
          T.must(link.source_issue),
          T.must(link.target_issue),
          entries: activity_recorder.entries
        )
        head(:no_content) # mutineer:disable-line return_nil -- implicit 204
      end

      private

      sig { returns(ActiveRecord::Relation) }
      def issues
        IssuePolicy.scope_for(current_user)
      end

      sig { returns(Issue) }
      def find_issue
        ::Issues::IdentifierQuery.call(
          issues:, identifier: params[:issue_identifier]
        )
      end

      sig { returns(T.nilable(Issue)) }
      def other_issue
        ::Issues::IdentifierQuery.call(
          issues:, identifier: params[:issue].to_s
        )
      rescue ActiveRecord::RecordNotFound
        nil
      end

      sig { params(issue: Issue).returns(::Issues::LinkForm) }
      def link_form(issue)
        ::Issues::LinkForm.new(
          issue:,
          type: params[:type],
          other_issue:,
          recorder: activity_recorder
        )
      end

      sig { returns(::Issues::ActivityRecorder) }
      def activity_recorder
        @activity_recorder ||= T.let(
          ::Issues::ActivityRecorder.new(token: current_api_token),
          T.nilable(::Issues::ActivityRecorder)
        )
      end

      sig { params(form: ::Issues::LinkForm).void }
      def render_errors(form)
        render(
          json: {errors: form.errors.full_messages},
          status: :unprocessable_content
        )
      end
    end
  end
end

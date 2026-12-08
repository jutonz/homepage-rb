# typed: true

module Api
  module Issues
    class LinksController < BaseController
      before_action :ensure_authenticated!
      after_action :verify_authorized

      rescue_from(ActiveRecord::RecordNotFound) do
        render(json: {error: "Issue not found"}, status: :not_found)
      end

      def show
        issue = authorize(find_issue, :show?)
        results = ::Issues::LinksQuery.call(issue:)

        render(json: {links: results.map { entry(it.type, it.other_issue) }})
      end

      def create
        issue = authorize(find_issue, :update?)
        form = link_form(issue)

        if form.save
          render(
            json: {link: entry(form.type, form.other_issue)},
            status: :created
          )
        else
          render_errors(form)
        end
      end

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
        head(:no_content) # mutineer:disable-line return_nil -- implicit 204
      end

      private

      def issues
        IssuePolicy.scope_for(current_user)
      end

      def find_issue
        ::Issues::IdentifierQuery.call(
          issues:, identifier: params[:issue_identifier]
        )
      end

      def other_issue
        ::Issues::IdentifierQuery.call(
          issues:, identifier: params[:issue].to_s
        )
      rescue ActiveRecord::RecordNotFound
        nil
      end

      def link_form(issue)
        ::Issues::LinkForm.new(
          issue:,
          type: params[:type],
          other_issue:,
          recorder: activity_recorder
        )
      end

      def activity_recorder
        ::Issues::ActivityRecorder.new(token: current_api_token)
      end

      def render_errors(form)
        render(
          json: {errors: form.errors.full_messages},
          status: :unprocessable_content
        )
      end

      def entry(type, other)
        {
          type:,
          issue: {
            identifier: other.identifier,
            title: other.title,
            status: other.status
          }
        }
      end
    end
  end
end

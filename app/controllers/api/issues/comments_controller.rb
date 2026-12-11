# typed: strict

module Api
  module Issues
    class CommentsController < BaseController
      before_action :ensure_authenticated!
      after_action :verify_authorized

      rescue_from(ActiveRecord::RecordNotFound) do
        render(json: {error: "Issue not found"}, status: :not_found)
      end

      sig { void }
      def index
        issue = authorize(find_issue, :show?)
        comments = ::Issues::Comment.where(issue:).order(:created_at, :id)

        render(json: {comments: comments.map { entry(it) }})
      end

      sig { void }
      def create
        issue = authorize(find_issue, :update?)
        comment = ::Issues::Comment.new(
          issue:,
          body: params.expect(comment: [:body])[:body],
          api_token_name: current_api_token&.name
        )

        if comment.save
          render(json: {comment: entry(comment)}, status: :created)
        else
          render(
            json: {errors: comment.errors.full_messages},
            status: :unprocessable_content
          )
        end
      end

      private

      sig { returns(Issue) }
      def find_issue
        ::Issues::IdentifierQuery.call(
          issues: IssuePolicy.scope_for(current_user),
          identifier: params[:issue_identifier]
        )
      end

      sig do
        params(comment: ::Issues::Comment)
          .returns(T::Hash[Symbol, T.untyped])
      end
      def entry(comment)
        {
          id: comment.id,
          body: comment.body,
          created_at: comment.created_at,
          updated_at: comment.updated_at,
          via: comment.api_token_name
        }
      end
    end
  end
end

# typed: strict

module Api
  module Issues
    class CommentsController < BaseController
      before_action :ensure_authenticated!
      after_action :verify_authorized

      COMMENT_ID = /\A[1-9][0-9]*\z/

      rescue_from(ActiveRecord::RecordNotFound) do |error|
        T.bind(self, Api::Issues::CommentsController)
        render(
          json: {error: not_found_message(error)},
          status: :not_found
        )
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
          ::Issues::Broadcaster.comment_added(comment)
          render(json: {comment: entry(comment)}, status: :created)
        else
          render(
            json: {errors: comment.errors.full_messages},
            status: :unprocessable_content
          )
        end
      end

      sig { void }
      def update
        comment = authorize(find_comment, :update?)

        if comment.update(body: params.expect(comment: [:body])[:body])
          ::Issues::Broadcaster.comment_edited(comment)
          render(json: {comment: entry(comment)})
        else
          render(
            json: {errors: comment.errors.full_messages},
            status: :unprocessable_content
          )
        end
      end

      sig { void }
      def destroy
        comment = authorize(find_comment, :destroy?)
        comment.destroy!
        ::Issues::Broadcaster.comment_deleted(comment)

        render(json: {comment: entry(comment)})
      end

      private

      sig { returns(::Issues::Comment) }
      def find_comment
        issue = find_issue
        id = params[:id].to_s
        unless COMMENT_ID.match?(id)
          raise(
            ActiveRecord::RecordNotFound.new(
              nil, # mutineer:disable-line boolean_literal -- message unused
              ::Issues::Comment.to_s
            )
          )
        end

        ::Issues::CommentPolicy.scope_for(current_user)
          .where(issue:)
          .find(id)
      end

      sig { params(error: ActiveRecord::RecordNotFound).returns(String) }
      def not_found_message(error)
        if error.model == ::Issues::Comment.to_s
          "Comment not found"
        else
          "Issue not found"
        end
      end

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

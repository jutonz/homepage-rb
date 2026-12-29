# typed: strict

module Issues
  class CommentsController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def create
      issue = authorize(find_issue, :update?)
      comment = authorize(
        Issues::Comment.new(issue:, body: comment_params[:body]),
        :create?
      )

      if comment.save
        Issues::Broadcaster.comment_added(comment)
        respond_with_timeline(issue)
      else
        respond_with_errors(issue, comment)
      end
    end

    sig { void }
    def show
      comment = authorize(find_comment, :show?)

      render(
        Issues::CommentComponent.new(comment:),
        layout: false,
        content_type: "text/html"
      )
    end

    sig { void }
    def edit
      comment = authorize(find_comment, :update?)

      render(Issues::CommentFormComponent.new(comment:), layout: false)
    end

    sig { void }
    def update
      comment = authorize(find_comment, :update?)

      if comment.update(comment_params)
        Issues::Broadcaster.comment_edited(comment)
        redirect_to(
          issue_comment_path(comment.issue, comment),
          status: :see_other
        )
      else
        render(
          Issues::CommentFormComponent.new(comment:),
          layout: false,
          content_type: "text/html",
          status: :unprocessable_content
        )
      end
    end

    sig { void }
    def destroy
      comment = authorize(find_comment, :destroy?)
      comment.destroy!
      Issues::Broadcaster.comment_deleted(comment)

      respond_to do |format|
        format.turbo_stream do
          render(
            turbo_stream: turbo_stream.replace(
              Issues::TimelineComponent::ID,
              Issues::TimelineComponent.new(issue: T.must(comment.issue))
            )
          )
        end
        format.html do
          redirect_to(issue_path(comment.issue), status: :see_other)
        end
      end
    end

    private

    sig { params(issue: Issue).void }
    def respond_with_timeline(issue)
      respond_to do |format|
        format.turbo_stream do
          render(
            turbo_stream: turbo_stream.replace(
              Issues::TimelineComponent::ID,
              Issues::TimelineComponent.new(issue:)
            )
          )
        end
        format.html { redirect_to(issue_path(issue), status: :see_other) }
      end
    end

    sig { params(issue: Issue, comment: Issues::Comment).void }
    def respond_with_errors(issue, comment)
      respond_to do |format|
        format.turbo_stream do
          render(
            turbo_stream: turbo_stream.replace(
              "new_comment",
              Issues::CommentFormComponent.new(comment:)
            ),
            status: :unprocessable_content
          )
        end
        format.html do
          @issue = T.let(issue, T.nilable(Issue))
          @comment = T.let(comment, T.nilable(Issues::Comment))
          render(
            "issues/show",
            layout: "issues",
            formats: [:html],
            status: :unprocessable_content
          )
        end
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

    sig { returns(Issues::Comment) }
    def find_comment
      Issues::CommentPolicy.scope_for(current_user)
        .where(issue: path_lookup.issue)
        .find(params[:id])
    end

    sig { returns(ActionController::Parameters) }
    def comment_params
      params.expect(comment: [:body])
    end
  end
end

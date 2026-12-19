# typed: strict

class IssuesController < ApplicationController
  ISSUE_KEYS = T.let(
    %i[title status description pr_url].freeze,
    T::Array[Symbol]
  )

  before_action :ensure_authenticated!
  after_action :verify_authorized

  sig { void }
  def new
    @labels = T.let(user_labels, T.nilable(ActiveRecord::Relation))
    @project = T.let(find_project, T.nilable(Issues::Project))
    @issue = T.let(
      authorize(
        current_user.issues.new(project: @project, **prefilled_params)
      ),
      T.nilable(Issue)
    )
  end

  sig { void }
  def create
    @project = T.let(find_project, T.nilable(Issues::Project))
    @issue = authorize(
      T.let(current_user.issues.new(project: @project, **issue_params), Issue)
    )
    @labels = T.let(user_labels, T.nilable(ActiveRecord::Relation))

    saved = Issues::ActivityRecorder.new.create(@issue) do
      @issue.save_with_labels(selected_labels)
    end

    if saved
      Issues::Broadcaster.issue_changed(@issue)
      redirect_to(
        issue_path(@issue),
        notice: "Issue was successfully created."
      )
    else
      render(:new, status: :unprocessable_content)
    end
  end

  sig { void }
  def show
    @issue = authorize(find_issue)
  end

  sig { void }
  def edit
    @issue = authorize(find_issue)
    @project = T.let(@issue.project, T.nilable(Issues::Project))
    @labels = T.let(user_labels, T.nilable(ActiveRecord::Relation))
  end

  sig { void }
  def update
    @issue = authorize(find_issue)
    @project = T.let(@issue.project, T.nilable(Issues::Project))
    @labels = T.let(user_labels, T.nilable(ActiveRecord::Relation))

    @issue.assign_attributes(issue_params)
    recorder = Issues::ActivityRecorder.new
    saved = recorder.save(@issue) do
      @issue.save_with_labels(selected_labels)
    end

    if saved
      Issues::Broadcaster.issue_changed(@issue, entries: recorder.entries)
      redirect_to(
        issue_path(@issue),
        notice: "Issue was successfully updated."
      )
    else
      render(:edit, status: :unprocessable_content)
    end
  end

  sig { void }
  def destroy
    issue = authorize(find_issue)
    Issues::Broadcaster.issue_deleted(issue) { issue.destroy! }

    redirect_to(
      project_path(issue.project),
      status: :see_other,
      notice: "Issue was successfully deleted."
    )
  end

  private

  sig { returns(Issue) }
  def find_issue
    IssuePolicy.scope_for(current_user).find(params[:id])
  end

  sig { returns(Issues::Project) }
  def find_project
    Issues::ProjectPolicy.scope_for(current_user).find(params[:project_id])
  end

  sig { returns(ActiveRecord::Relation) }
  def user_labels
    Issues::LabelPolicy.scope_for(current_user).in_name_order
  end

  sig { returns(ActiveRecord::Relation) }
  def selected_labels
    user_labels.where(id: Array(params.dig(:issue, :label_ids)))
  end

  sig { returns(ActionController::Parameters) }
  def issue_params
    params.expect(issue: ISSUE_KEYS)
  end

  sig { returns(ActionController::Parameters) }
  def prefilled_params
    params.fetch(:issue, {}).permit(*ISSUE_KEYS)
  end
end

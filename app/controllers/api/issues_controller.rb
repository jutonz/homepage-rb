# typed: strict

module Api
  class IssuesController < BaseController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    rescue_from(ActiveRecord::RecordNotFound) do
      render(json: {error: "Issue not found"}, status: :not_found)
    end

    rescue_from(::Issues::ProjectKeyQuery::UnknownProject) do |error|
      render(json: {error: error.message}, status: :not_found)
    end

    rescue_from(::Issues::ListQuery::UnknownStatus) do |error|
      render(json: {error: error.message}, status: :unprocessable_entity)
    end

    rescue_from(::Issues::ListQuery::InvalidLabels) do |error|
      render(json: {error: error.message}, status: :unprocessable_content)
    end

    sig { void }
    def index
      authorize(Issue)
      issues = ::Issues::ListQuery.call(
        issues: IssuePolicy.scope_for(current_user),
        projects: ::Issues::ProjectPolicy.scope_for(current_user),
        labels: ::Issues::LabelPolicy.scope_for(current_user),
        label_names: params[:labels],
        project_key: string_param(:project),
        status: string_param(:status),
        all: params[:all] == "true",
        search: string_param(:search)
      )
      render(json: {issues: issues.map { |issue| entry(issue) }})
    end

    sig { void }
    def show
      issue = authorize(find_issue)
      links = ::Issues::LinksQuery.call(issue:).map do
        Issues::LinkEntry.call(type: it.type, other_issue: it.other_issue)
      end
      sub_issues = sub_issue_entries(issue)
      render(json: {issue: entry(issue).merge(sub_issues:, links:)})
    end

    sig { void }
    def destroy
      issue = authorize(find_issue)
      deleted = entry(issue)
      ::Issues::Broadcaster.issue_deleted(issue) { issue.destroy! }
      render(json: {issue: deleted})
    end

    sig { void }
    def update
      issue = authorize(find_issue)
      issue.assign_attributes(update_attributes)
      resolved = resolve_labels(params[:labels])
      parent = resolve_parent
      issue.parent = parent.parent if parent.change
      recorder = ::Issues::ActivityRecorder.new(token: current_api_token)
      saved = parent.errors.empty? && save_update(issue, resolved, recorder)
      if saved
        ::Issues::Broadcaster.issue_changed(issue, entries: recorder.entries)
        render(json: {issue: entry(issue)})
      else
        render_refusal(issue, (resolved&.errors || []) + parent.errors)
      end
    end

    sig { void }
    def create
      issue = authorize(current_user.issues.new(create_attributes))
      resolved = ::Issues::LabelNamesQuery.call(
        labels: ::Issues::LabelPolicy.scope_for(current_user),
        names: params.fetch(:labels, [])
      )
      parent = resolve_parent
      issue.parent = parent.parent
      recorder = ::Issues::ActivityRecorder.new(token: current_api_token)
      if resolved.errors.empty? && parent.errors.empty? &&
          recorder.create(issue) { issue.save_with_labels(resolved.labels) }
        ::Issues::Broadcaster.issue_changed(issue)
        render(json: {issue: entry(issue)}, status: :created)
      else
        render_refusal(issue, resolved.errors + parent.errors)
      end
    end

    private

    sig do
      params(
        issue: Issue,
        resolved: T.nilable(::Issues::LabelNamesQuery::Result),
        recorder: ::Issues::ActivityRecorder
      ).returns(T::Boolean)
    end
    def save_update(issue, resolved, recorder)
      recorder.save(issue) do
        if resolved.nil?
          issue.save_with_number
        else
          resolved.errors.empty? && issue.save_with_labels(resolved.labels)
        end
      end
    end

    sig { params(issue: Issue, extra_errors: T::Array[String]).void }
    def render_refusal(issue, extra_errors)
      issue.validate
      extra_errors.each { issue.errors.add(:base, it) }
      render(
        json: {errors: issue.errors.full_messages},
        status: :unprocessable_content
      )
    end

    sig { returns(::Issues::ParentParamQuery::Result) }
    def resolve_parent
      ::Issues::ParentParamQuery.call(
        issues: IssuePolicy.scope_for(current_user),
        value: params[:parent]
      )
    end

    sig { params(issue: Issue).returns(T::Array[T::Hash[Symbol, String]]) }
    def sub_issue_entries(issue)
      issue.sub_issues.includes(:project).order(:number).map do
        {identifier: it.identifier, title: it.title, status: it.status}
      end
    end

    sig { returns(Issue) }
    def find_issue
      ::Issues::IdentifierQuery.call(
        issues: IssuePolicy.scope_for(current_user),
        identifier: params[:identifier]
      )
    end

    sig do
      params(names: T.untyped)
        .returns(T.nilable(::Issues::LabelNamesQuery::Result))
    end
    def resolve_labels(names)
      return nil if names.nil?

      ::Issues::LabelNamesQuery.call(
        labels: ::Issues::LabelPolicy.scope_for(current_user),
        names:
      )
    end

    sig { returns(T::Hash[Symbol, T.untyped]) }
    def update_attributes
      ::Issues::UpdateAttributes.call(
        title: params[:title],
        status: params[:status],
        description: params[:description],
        pr_url: params[:pr_url]
      )
    end

    sig { returns(T::Hash[Symbol, T.untyped]) }
    def create_attributes
      ::Issues::CreateAttributes.call(
        projects: ::Issues::ProjectPolicy.scope_for(current_user),
        project: params[:project],
        title: params[:title],
        status: params[:status],
        description: params[:description]
      )
    end

    sig { params(name: Symbol).returns(T.nilable(String)) }
    def string_param(name)
      value = params[name]
      return nil if value.nil?
      value.is_a?(String) ? value : ""
    end

    sig { params(issue: Issue).returns(T::Hash[Symbol, T.untyped]) }
    def entry(issue)
      {
        identifier: issue.identifier,
        title: issue.title,
        status: issue.status,
        project_key: T.must(issue.project).key,
        parent: issue.parent&.identifier,
        pr_url: issue.pr_url,
        description: issue.description,
        labels: issue.labels.map(&:name),
        url: issue_url(issue)
      }
    end
  end
end

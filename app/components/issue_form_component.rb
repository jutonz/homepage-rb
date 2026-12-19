# typed: strict

class IssueFormComponent < ApplicationComponent
  erb_template <<~ERB
    <%= helpers.simple_form_for(
      @issue,
      url: form_url,
      html: {data: {controller: "submit-shortcut"}}
    ) do |form| %>
      <%= form.input(:title, autofocus: true) %>
      <%= form.input(
        :status,
        collection: Issue.statuses.map { |key, label| [label, key] },
        include_blank: false,
        selected: selected_status
      ) %>
      <%= form.input(:pr_url, label: "Pull request URL") %>
      <%= form.label(:description) %>
      <%= render(
        MarkdownEditorComponent.new(
          form:, attribute: :description, id: "issue_description", rows: 12
        )
      ) %>
      <%= form.button(:submit, class: "mt-4") %>
    <% end %>
  ERB

  sig { params(issue: Issue).void }
  def initialize(issue:)
    @issue = issue
  end

  private

  sig { returns(T.nilable(String)) }
  def form_url
    return if @issue.persisted?

    helpers.project_issues_path(T.must(@issue.project))
  end

  sig { returns(T.nilable(String)) }
  def selected_status
    if Issue.statuses.key?(@issue.status)
      @issue.status
    else
      @issue.status_in_database
    end
  end
end

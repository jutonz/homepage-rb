# typed: true

class IssueFormComponent < ApplicationComponent
  erb_template <<~ERB
    <%= helpers.simple_form_for(
      @issue,
      html: {data: {controller: "submit-shortcut"}}
    ) do |form| %>
      <%= form.input(:title, autofocus: true) %>
      <%= form.association(
        :project,
        collection: @projects,
        prompt: "Select a project",
        required: true
      ) %>
      <%= form.input(
        :status,
        collection: Issue.statuses.map { |key, label| [label, key] },
        include_blank: false,
        selected: selected_status
      ) %>
      <%= form.input(:pr_url, label: "Pull request URL") %>
      <% if @labels.any? %>
        <%= form.association(:labels, as: :check_boxes, collection: @labels) %>
      <% end %>
      <%= form.label(:description) %>
      <div
        data-controller="markdown-preview"
        data-markdown-preview-url-value="<%= preview_url %>"
      >
        <div role="tablist" class="mb-2 flex gap-1">
          <button
            type="button"
            role="tab"
            id="issue_description_write_tab"
            aria-selected="true"
            aria-controls="issue_description_write"
            data-markdown-preview-target="writeTab"
            data-action="click->markdown-preview#write"
            class="px-3 py-1 text-sm border-b-2 border-blue-600 text-gray-900"
          >Write</button>
          <button
            type="button"
            role="tab"
            id="issue_description_preview_tab"
            aria-selected="false"
            aria-controls="issue_description_preview"
            data-markdown-preview-target="previewTab"
            data-action="click->markdown-preview#preview"
            class="
              px-3 py-1 text-sm border-b-2 border-transparent text-gray-500
            "
          >Preview</button>
        </div>
        <div
          id="issue_description_write"
          role="tabpanel"
          aria-labelledby="issue_description_write_tab"
          data-markdown-preview-target="writePanel"
        >
          <%= form.text_area(
            :description,
            rows: 12,
            class: "w-full resize-y",
            data: {
              markdown_preview_target: "input",
              action: "keydown->submit-shortcut#submit"
            }
          ) %>
        </div>
        <div
          id="issue_description_preview"
          role="tabpanel"
          aria-labelledby="issue_description_preview_tab"
          hidden
          class="min-h-78"
          data-markdown-preview-target="previewPanel"
        >
          <p
            aria-live="polite"
            class="text-sm text-gray-500"
            data-markdown-preview-target="status"
          ></p>
          <div data-markdown-preview-target="output"></div>
        </div>
      </div>
      <%= form.button(:submit, class: "mt-4") %>
    <% end %>
  ERB

  sig do
    params(
      issue: Issue,
      projects: T::Enumerable[Issues::Project],
      labels: T::Enumerable[Issues::Label]
    ).void
  end
  def initialize(issue:, projects:, labels:)
    @issue = issue
    @projects = projects
    @labels = labels
  end

  private

  sig { returns(String) }
  def preview_url
    helpers.description_preview_path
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

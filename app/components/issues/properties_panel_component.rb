# typed: strict

module Issues
  class PropertiesPanelComponent < ApplicationComponent
    ID = "issue_properties"

    erb_template <<~ERB
      <aside
        id="<%= ID %>"
        aria-label="Properties panel"
        class="flex flex-col gap-4"
      >
        <section>
          <h2 class="mb-1 text-sm font-medium text-fg-muted">Status</h2>
          <%= render(Issues::StatusMenuComponent.new(issue: @issue)) %>
        </section>
        <section>
          <h2 class="mb-1 text-sm font-medium text-fg-muted">Project</h2>
          <%= link_to(
            @issue.project.name,
            helpers.project_path(@issue.project),
            class: "text-sm text-blue-600 dark:text-blue-400 " \
              "hover:text-blue-800 dark:hover:text-blue-300"
          ) %>
        </section>
        <section>
          <h2 class="mb-1 text-sm font-medium text-fg-muted">Parent</h2>
          <% if @issue.parent %>
            <%= link_to(
              parent_label,
              helpers.issue_path(@issue.parent),
              class: "text-sm text-blue-600 dark:text-blue-400 " \
                "hover:text-blue-800 dark:hover:text-blue-300"
            ) %>
            <%= button_to(
              "Remove parent",
              helpers.issue_parent_path(@issue),
              method: :delete,
              class: "mt-1 block text-sm text-fg-muted"
            ) %>
          <% else %>
            <p class="text-sm text-fg-muted">None</p>
          <% end %>
          <button
            type="button"
            commandfor="<%= Issues::KeyboardShortcutsComponent::PALETTE_ID %>"
            command="--add-parent"
            class="
              mt-1 block text-sm text-blue-600 dark:text-blue-400
              hover:text-blue-800 dark:hover:text-blue-300
            "
          ><%= @issue.parent_id ? "Change parent" : "Add parent" %></button>
        </section>
        <section>
          <h2 class="mb-1 text-sm font-medium text-fg-muted">Labels</h2>
          <div class="flex flex-wrap items-center gap-2">
            <%= render(Issues::AttachedLabelsComponent.new(labels: @labels)) %>
            <%= render(
              Issues::LabelMenuComponent.new(issue: @issue, attached: @labels)
            ) %>
          </div>
        </section>
        <section>
          <h2 class="mb-1 text-sm font-medium text-fg-muted">Pull request</h2>
          <% if @issue.pr_url %>
            <%= link_to(
              pr_link_text(@issue.pr_url),
              @issue.pr_url,
              target: "_blank",
              rel: "noopener noreferrer",
              class: "text-sm text-blue-600 dark:text-blue-400 " \
                "hover:text-blue-800 dark:hover:text-blue-300"
            ) %>
          <% else %>
            <p class="text-sm text-fg-muted">None</p>
          <% end %>
        </section>
        <section data-role="branch-name">
          <h2 class="mb-1 text-sm font-medium text-fg-muted">Branch</h2>
          <div class="flex flex-wrap items-center gap-2">
            <%= content_tag(
              :code,
              @issue.branch_name,
              class: "max-w-full break-words font-mono text-sm"
            ) %>
            <%= render(
              CopyButtonComponent.new(
                value: @issue.branch_name,
                label: "Copy branch name"
              )
            ) %>
          </div>
        </section>
      </aside>
    ERB

    sig { params(issue: Issue).returns(String) }
    def self.container_id(issue)
      ActionView::RecordIdentifier.dom_id(issue, :properties)
    end

    sig { params(issue: Issue).void }
    def initialize(issue:)
      @issue = issue
      @labels = T.let(issue.labels.to_a, T::Array[Issues::Label])
    end

    private

    sig { returns(String) }
    def parent_results_frame_id
      Issues::ParentSearchResultsComponent::FRAME_ID
    end

    sig { returns(String) }
    def parent_label
      parent = T.must(@issue.parent)
      "#{parent.identifier} #{parent.title}"
    end

    sig { params(pr_url: String).returns(String) }
    def pr_link_text(pr_url)
      number = Issues::GithubPullUrl.number(pr_url)
      number ? "##{number}" : "Pull request"
    end
  end
end

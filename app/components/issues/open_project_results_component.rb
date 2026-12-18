# typed: strict

module Issues
  class OpenProjectResultsComponent < ApplicationComponent
    FRAME_ID = "open_project_results"

    erb_template <<~ERB
      <%= helpers.turbo_frame_tag(FRAME_ID, target: "_top") do %>
        <% @projects.each do |project| %>
          <%= helpers.link_to(
            helpers.project_path(project),
            data: {role: "palette-result"},
            class: "block px-3 py-2 rounded-sm data-active:bg-sky-100 " \
              "dark:data-active:bg-sky-950"
          ) do %>
            <span class="text-fg-muted"><%= project.key %></span>
            <%= project.name %>
          <% end %>
        <% end %>
        <% if @projects.none? %>
          <% if blank_query? %>
            <p class="px-3 py-2 text-fg-muted">No projects yet</p>
            <%= helpers.link_to(
              "New Project",
              helpers.new_project_path,
              class: "block px-3 py-2"
            ) %>
          <% else %>
            <p class="px-3 py-2 text-fg-muted">No matching projects</p>
          <% end %>
        <% end %>
      <% end %>
    ERB

    sig do
      params(
        projects: T::Enumerable[Issues::Project],
        query: T.nilable(String)
      ).void
    end
    def initialize(projects:, query:)
      @projects = T.let(projects, T::Enumerable[Issues::Project])
      @query = T.let(query, T.nilable(String))
    end

    private

    sig { returns(T::Boolean) }
    def blank_query?
      @query.to_s.strip.empty?
    end
  end
end

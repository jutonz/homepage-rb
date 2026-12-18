# typed: strict

module Issues
  class PaletteResultsComponent < ApplicationComponent
    FRAME_ID = "command_palette_results"

    erb_template <<~ERB
      <%= helpers.turbo_frame_tag(FRAME_ID, target: "_top") do %>
        <% if @search.projects.any? %>
          <h4 class="px-3 pt-3 text-xs font-semibold text-fg-muted">
            Projects
          </h4>
          <% @search.projects.each do |project| %>
            <%= link_to(
              helpers.project_path(project),
              data: {role: "palette-result"},
              class: "block px-3 py-2 rounded-sm data-active:bg-sky-100 " \
                "dark:data-active:bg-sky-950"
            ) do %>
              <span class="text-fg-muted"><%= project.key %></span>
              <%= project.name %>
            <% end %>
          <% end %>
        <% end %>
        <% if @search.issues.any? %>
          <h4 class="px-3 pt-3 text-xs font-semibold text-fg-muted">
            Issues
          </h4>
          <% @search.issues.each do |issue| %>
            <%= link_to(
              helpers.issue_path(issue),
              data: {role: "palette-result"},
              class: "block px-3 py-2 rounded-sm data-active:bg-sky-100 " \
                "dark:data-active:bg-sky-950"
            ) do %>
              <span class="text-fg-muted"><%= issue.identifier %></span>
              <%= issue.title %>
            <% end %>
          <% end %>
        <% end %>
        <% if empty_result? %>
          <p class="px-3 py-2 text-fg-muted" data-role="palette-empty">
            No Issues or Projects match "<%= @search.query %>"
          </p>
        <% end %>
      <% end %>
    ERB

    sig { params(search: Issues::PaletteSearch).void }
    def initialize(search:)
      @search = T.let(search, Issues::PaletteSearch)
    end

    private

    sig { returns(T::Boolean) }
    def empty_result?
      @search.query.present? &&
        @search.projects.none? &&
        @search.issues.none?
    end
  end
end

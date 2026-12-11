# typed: strict

module Issues
  class LinksComponent < ApplicationComponent
    ID = "issue_links"
    GROUPS = Issues::Link::READINGS

    erb_template <<~ERB
      <section id="<%= ID %>" class="mt-6">
        <h2 class="text-lg font-semibold">Links</h2>
        <% GROUPS.each do |type, label| %>
          <% rows = @results.select { it.type == type } %>
          <% next if rows.empty? %>
          <h3 class="mt-3 text-sm font-semibold text-gray-500"><%= label %></h3>
          <ul>
            <% rows.each do |result| %>
              <%= render(
                Issues::LinkRowComponent.new(issue: @issue, result:)
              ) %>
            <% end %>
          </ul>
        <% end %>
        <form
          action="<%= helpers.issue_link_search_path(@issue) %>"
          method="get"
          data-turbo-frame="<%= Issues::LinkSearchResultsComponent::FRAME_ID %>"
          data-controller="auto-submit-form"
          class="mt-3 flex gap-2"
        >
          <select
            name="type"
            aria-label="Link type"
            data-action="change->auto-submit-form#submit"
          >
            <% GROUPS.each do |type, label| %>
              <option value="<%= type %>"><%= label %></option>
            <% end %>
          </select>
          <input
            type="search"
            name="query"
            autocomplete="off"
            aria-label="Find an Issue to link"
            data-auto-submit-form-target="query"
            data-action="input->auto-submit-form#submit"
            class="grow min-w-0"
          >
        </form>
        <%= helpers.turbo_frame_tag(
          Issues::LinkSearchResultsComponent::FRAME_ID,
          target: "_top"
        ) %>
      </section>
    ERB

    sig { params(issue: Issue).void }
    def initialize(issue:)
      @issue = T.let(issue, Issue)
      @results = T.let(
        Issues::LinksQuery.call(issue:),
        T::Array[Issues::LinksQuery::Result]
      )
    end
  end
end

# typed: strict

module Issues
  class LinkRowsComponent < ApplicationComponent
    GROUPS = Issues::Link::READINGS

    erb_template <<~ERB
      <div id="<%= self.class.target_id(@issue) %>">
        <% GROUPS.each do |type, label| %>
          <% rows = @results.select { it.type == type } %>
          <% next if rows.empty? %>
          <div class="border-b border-line last:border-b-0 px-4 py-2">
            <h3 class="text-xs font-medium text-fg-muted"><%= label %></h3>
            <ul class="divide-y divide-line">
              <% rows.each do |result| %>
                <%= render(
                  Issues::LinkRowComponent.new(issue: @issue, result:)
                ) %>
              <% end %>
            </ul>
          </div>
        <% end %>
        <% if @results.empty? %>
          <p class="px-4 py-2 text-fg-muted">No links</p>
        <% end %>
      </div>
    ERB

    sig { params(issue: Issue).returns(String) }
    def self.target_id(issue)
      ActionView::RecordIdentifier.dom_id(issue, :link_rows)
    end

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

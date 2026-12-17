# typed: strict

module Issues
  class TimelineComponent < ApplicationComponent
    ID = "issue_timeline"

    erb_template <<~ERB
      <section id="<%= ID %>" class="mt-6">
        <h2 class="text-lg font-semibold">Timeline</h2>
        <% if @items.empty? %>
          <p class="mt-2 text-sm text-gray-500">No activity yet.</p>
        <% end %>
        <ol
          id="<%= self.class.list_id(@issue) %>"
          class="mt-2"
          <%= "hidden" if @items.empty? %>
        >
          <% @items.each do |item| %>
            <% if item.is_a?(Issues::Comment) %>
              <%= render(Issues::CommentComponent.new(comment: item)) %>
            <% else %>
              <%= render(Issues::ActivityEntryComponent.new(entry: item)) %>
            <% end %>
          <% end %>
        </ol>
        <%= render(Issues::CommentFormComponent.new(comment: @comment)) %>
      </section>
    ERB

    sig { params(issue: Issue).returns(String) }
    def self.list_id(issue)
      ActionView::RecordIdentifier.dom_id(issue, :timeline)
    end

    sig { params(issue: Issue, comment: T.nilable(Issues::Comment)).void }
    def initialize(issue:, comment: nil)
      @issue = T.let(issue, Issue)
      @items = T.let(
        Issues::TimelineQuery.call(issue:),
        T::Array[Issues::TimelineQuery::Item]
      )
      @comment = T.let(
        comment || Issues::Comment.new(issue:), Issues::Comment
      )
    end
  end
end

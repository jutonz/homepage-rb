# typed: strict

module Issues
  class TimelineComponent < ApplicationComponent
    ID = "issue_timeline"

    erb_template <<~ERB
      <section id="<%= ID %>" class="mt-6">
        <h2 class="text-lg font-semibold">Timeline</h2>
        <% if @items.empty? %>
          <p class="mt-2 text-sm text-gray-500">No activity yet.</p>
        <% else %>
          <ol class="mt-2">
            <% @items.each do |item| %>
              <% if item.is_a?(Issues::Comment) %>
                <%= render(Issues::CommentComponent.new(comment: item)) %>
              <% else %>
                <%= render(Issues::ActivityEntryComponent.new(entry: item)) %>
              <% end %>
            <% end %>
          </ol>
        <% end %>
        <%= render(Issues::CommentFormComponent.new(comment: @comment)) %>
      </section>
    ERB

    sig { params(issue: Issue, comment: T.nilable(Issues::Comment)).void }
    def initialize(issue:, comment: nil)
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

# typed: strict

module Issues
  class LinkRowComponent < ApplicationComponent
    erb_template <<~ERB
      <li
        id="<%= self.class.target_id(issue: @issue, link: @result.link) %>"
        class="flex items-center gap-2 py-1.5"
      >
        <%= link_to(
          helpers.issue_path(@result.other_issue),
          class: "min-w-0 break-words hover:underline"
        ) do %>
          <span class="text-fg-muted">
            <%= @result.other_issue.identifier %>
          </span>
          <%= @result.other_issue.title %>
        <% end %>
        <span class="ml-auto shrink-0 whitespace-nowrap">
          <%= render(
            IssueStatusPillComponent.new(issue: @result.other_issue)
          ) %>
        </span>
        <%= helpers.button_to(
          "×",
          helpers.issue_link_path(@issue, @result.link),
          method: :delete,
          class: "
            shrink-0 rounded-sm px-1.5 text-lg leading-none text-fg-subtle
            hover:bg-surface-strong hover:text-fg
            focus-visible:ring-2 focus-visible:ring-sky-500
          ",
          title: "Remove link",
          aria: {label: "Remove link to \#{@result.other_issue.identifier}"},
          form: {
            data: {
              turbo_confirm:
                "Remove the link to \#{@result.other_issue.identifier}?"
            }
          }
        ) %>
      </li>
    ERB

    sig { params(issue: Issue, link: Issues::Link).returns(String) }
    def self.target_id(issue:, link:)
      ActionView::RecordIdentifier.dom_id(
        link, ActionView::RecordIdentifier.dom_id(issue)
      )
    end

    sig { params(issue: Issue, result: Issues::LinksQuery::Result).void }
    def initialize(issue:, result:)
      @issue = T.let(issue, Issue)
      @result = T.let(result, Issues::LinksQuery::Result)
    end
  end
end

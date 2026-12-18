# typed: strict

module Issues
  class CommentComponent < ApplicationComponent
    erb_template <<~ERB
      <li
        id="<%= self.class.item_id(@comment) %>"
        class="group my-3 rounded-lg border border-line bg-surface p-4"
      >
        <%= helpers.turbo_frame_tag(helpers.dom_id(@comment)) do %>
          <div class="mb-2 flex items-start gap-x-2 text-sm">
            <div class="flex min-w-0 flex-wrap items-center gap-x-2 gap-y-1">
              <span class="break-all font-medium text-fg">
                <%= author %>
              </span>
              <span class="flex flex-wrap items-center gap-x-2 text-fg-muted">
                <%= render(
                  RelativeTimeComponent.new(time: @comment.created_at)
                ) %>
                <% if @comment.edited? %>
                  <span class="whitespace-nowrap">edited</span>
                <% end %>
                <% if @comment.api_token_name %>
                  <span class="whitespace-nowrap">
                    via <%= @comment.api_token_name %>
                  </span>
                <% end %>
              </span>
            </div>
            <button
              type="button"
              popovertarget="<%= menu_id %>"
              aria-label="Comment actions"
              class="
                ml-auto shrink-0 rounded p-1 text-fg-muted
                [@media(hover:hover)]:opacity-0 group-hover:opacity-100
                group-focus-within:opacity-100
                group-has-[:popover-open]:opacity-100
              "
            >
              <svg
                viewBox="0 0 20 20"
                fill="currentColor"
                class="size-5"
                aria-hidden="true"
              >
                <circle cx="4" cy="10" r="1.5" />
                <circle cx="10" cy="10" r="1.5" />
                <circle cx="16" cy="10" r="1.5" />
              </svg>
            </button>
            <div
              id="<%= menu_id %>"
              popover
              class="
                m-0 mt-1 w-32 rounded-md border border-line bg-surface py-1
                text-sm shadow-lg [position-area:bottom_span-left]
              "
            >
              <%= link_to(
                "Edit",
                edit_issue_comment_path(@comment.issue, @comment),
                class: "
                  block w-full px-3 py-1.5 text-left text-fg-secondary
                  hover:bg-surface-strong
                ".squish,
                aria: {label: "Edit comment"}
              ) %>
              <%= helpers.button_to(
                "Delete",
                issue_comment_path(@comment.issue, @comment),
                method: :delete,
                class: "
                  block w-full px-3 py-1.5 text-left text-red-600
                  dark:text-red-400
                  hover:bg-surface-strong
                ".squish,
                aria: {label: "Delete comment"},
                form: {
                  data: {
                    turbo_confirm: "Delete this comment?",
                    turbo_frame: "_top"
                  }
                }
              ) %>
            </div>
          </div>
          <%= render(MarkdownComponent.new(markdown: @comment.body)) %>
        <% end %>
      </li>
    ERB

    sig { params(comment: Issues::Comment).returns(String) }
    def self.item_id(comment)
      "#{ActionView::RecordIdentifier.dom_id(comment)}_item"
    end

    sig { params(comment: Issues::Comment).void }
    def initialize(comment:)
      @comment = T.let(comment, Issues::Comment)
    end

    private

    sig { returns(String) }
    def author = T.must(T.must(@comment.issue).user).email

    sig { returns(String) }
    def menu_id = "#{helpers.dom_id(@comment)}_actions"
  end
end

# typed: true

module Issues
  class CommentComponent < ApplicationComponent
    erb_template <<~ERB
      <li id="<%= self.class.item_id(@comment) %>" class="py-3">
        <%= helpers.turbo_frame_tag(helpers.dom_id(@comment)) do %>
          <div
            class="
              mb-1 flex flex-wrap items-center gap-x-2 gap-y-1 text-sm
              text-gray-500
            "
          >
            <%= render(RelativeTimeComponent.new(time: @comment.created_at)) %>
            <% if @comment.edited? %>
              <span class="whitespace-nowrap">edited</span>
            <% end %>
            <% if @comment.api_token_name %>
              <span class="whitespace-nowrap">
                via <%= @comment.api_token_name %>
              </span>
            <% end %>
            <%= link_to(
              "Edit",
              edit_issue_comment_path(@comment.issue, @comment),
              class: "button button--small button--secondary",
              aria: {label: "Edit comment"}
            ) %>
            <%= helpers.button_to(
              "Delete",
              issue_comment_path(@comment.issue, @comment),
              method: :delete,
              class: "button button--small button--danger",
              aria: {label: "Delete comment"},
              form: {
                data: {
                  turbo_confirm: "Delete this comment?",
                  turbo_frame: "_top"
                }
              }
            ) %>
          </div>
          <%= render(MarkdownComponent.new(markdown: @comment.body)) %>
        <% end %>
      </li>
    ERB

    def self.item_id(comment)
      "#{ActionView::RecordIdentifier.dom_id(comment)}_item"
    end

    def initialize(comment:)
      @comment = comment
    end
  end
end

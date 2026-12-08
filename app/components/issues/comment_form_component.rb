# typed: true

module Issues
  class CommentFormComponent < ApplicationComponent
    erb_template <<~ERB
      <% if @comment.persisted? %>
        <%= helpers.turbo_frame_tag(helpers.dom_id(@comment)) do %>
          <%= form %>
        <% end %>
      <% else %>
        <%= form %>
      <% end %>
    ERB

    def initialize(comment:)
      @comment = comment
    end

    private

    def form
      helpers.simple_form_for(
        [@comment.issue, @comment],
        html: {data: {controller: "submit-shortcut"}, class: "mt-3"}
      ) do |form|
        safe_join([
          errors,
          form.label(:body, "Comment", for: editor_id, class: "sr-only"),
          render(
            MarkdownEditorComponent.new(
              form:, attribute: :body, id: editor_id, rows: 4,
              preview_min_height: "min-h-28"
            )
          ),
          actions(form)
        ])
      end
    end

    def errors
      messages = @comment.errors.full_messages
      return if messages.empty?

      content_tag(
        :p, messages.to_sentence, class: "mb-2 text-sm text-red-600"
      )
    end

    def actions(form)
      buttons = [
        form.button(
          :submit,
          @comment.persisted? ? "Save" : "Comment",
          class: "mt-2"
        )
      ]
      if @comment.persisted?
        buttons << link_to(
          "Cancel",
          issue_comment_path(@comment.issue, @comment),
          class: "ml-2"
        )
      end
      safe_join(buttons)
    end

    def editor_id
      "#{helpers.dom_id(@comment)}_body"
    end
  end
end

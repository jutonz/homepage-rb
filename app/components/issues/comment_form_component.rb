# typed: strict

module Issues
  class CommentFormComponent < ApplicationComponent
    CARD_CLASS = "rounded-lg border border-line bg-surface px-4 py-3 my-3 " \
      "focus-within:border-sky-500 focus-within:ring-1 " \
      "focus-within:ring-sky-500"
    SUBMIT_CLASS = "grid size-8 shrink-0 cursor-pointer place-items-center " \
      "rounded-full bg-sky-500 text-white hover:bg-sky-700 " \
      "focus:outline-none focus-visible:ring-2 focus-visible:ring-sky-500 " \
      "focus-visible:ring-offset-2"
    ARROW_PATH = "M10 17a.75.75 0 0 1-.75-.75V5.612L5.29 9.77a.75.75 0 0 " \
      "1-1.08-1.04l5.25-5.5a.75.75 0 0 1 1.08 0l5.25 5.5a.75.75 0 1 " \
      "1-1.08 1.04l-3.96-4.158V16.25A.75.75 0 0 1 10 17Z"

    erb_template <<~ERB
      <% if @comment.persisted? %>
        <%= helpers.turbo_frame_tag(helpers.dom_id(@comment)) do %>
          <%= form %>
        <% end %>
      <% else %>
        <%= form %>
      <% end %>
    ERB

    sig { params(comment: Issues::Comment).void }
    def initialize(comment:)
      @comment = T.let(comment, Issues::Comment)
    end

    private

    sig { returns(ActiveSupport::SafeBuffer) }
    def form
      helpers.simple_form_for(
        [@comment.issue, @comment],
        html: {
          data: {
            controller: "submit-shortcut",
            comment_draft: (true unless @comment.persisted?),
            comment_edit: (true if @comment.persisted?)
          },
          class: @comment.persisted? ? nil : CARD_CLASS
        }
      ) do |form|
        safe_join([
          errors,
          form.label(:body, "Comment", for: editor_id, class: "sr-only"),
          render(
            MarkdownEditorComponent.new(
              form:, attribute: :body, id: editor_id, rows: 1,
              compact: true, placeholder:
            )
          ) { actions(form) }
        ])
      end
    end

    sig { returns(T.nilable(String)) }
    def placeholder
      "Leave a comment…" unless @comment.persisted?
    end

    sig { returns(T.nilable(ActiveSupport::SafeBuffer)) }
    def errors
      messages = @comment.errors.full_messages
      return if messages.empty?

      content_tag(
        :p, messages.to_sentence,
        class: "mb-2 text-sm text-red-600 dark:text-red-400"
      )
    end

    sig { params(form: T.untyped).returns(ActiveSupport::SafeBuffer) }
    def actions(form)
      @comment.persisted? ? edit_actions(form) : submit_arrow
    end

    sig { returns(ActiveSupport::SafeBuffer) }
    def submit_arrow
      tag.button(
        type: "submit",
        aria: {label: "Comment"},
        title: "Comment",
        class: SUBMIT_CLASS
      ) do
        tag.svg(
          viewBox: "0 0 20 20", fill: "currentColor", class: "size-4",
          aria: {hidden: true}
        ) do
          tag.path(
            "fill-rule": "evenodd", "clip-rule": "evenodd", d: ARROW_PATH
          )
        end
      end
    end

    sig { params(form: T.untyped).returns(ActiveSupport::SafeBuffer) }
    def edit_actions(form)
      tag.div(class: "flex items-center gap-3") do
        safe_join([
          link_to(
            "Cancel",
            issue_comment_path(@comment.issue, @comment),
            class: "text-sm text-fg-tertiary hover:text-fg"
          ),
          form.button(:submit, "Save", class: "button--small")
        ])
      end
    end

    sig { returns(String) }
    def editor_id
      "#{helpers.dom_id(@comment)}_body"
    end
  end
end

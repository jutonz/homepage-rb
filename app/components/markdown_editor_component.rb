# typed: strict

class MarkdownEditorComponent < ApplicationComponent
  DEFAULT_TAB = "px-3 py-1 text-sm border-b-2 border-transparent " \
    "text-fg-muted aria-selected:border-blue-600 " \
    "aria-selected:text-fg"
  COMPACT_TAB = "cursor-pointer rounded px-2 py-0.5 text-xs " \
    "text-fg-muted aria-selected:bg-surface aria-selected:text-fg " \
    "aria-selected:shadow-sm"
  COMPACT_TEXTAREA = "block max-h-96 w-full resize-none border-0 p-0 " \
    "leading-7 field-sizing-content placeholder:text-fg-subtle focus:ring-0"

  erb_template <<~ERB
    <div
      data-controller="markdown-preview"
      data-markdown-preview-url-value="<%= helpers.markdown_preview_path %>"
    >
      <% unless @compact %>
        <%= tablist %>
      <% end %>
      <div
        id="<%= @id %>_write"
        role="tabpanel"
        aria-labelledby="<%= @id %>_write_tab"
        data-markdown-preview-target="writePanel"
      >
        <%= @form.text_area(
          @attribute,
          id: @id,
          rows: @rows,
          placeholder: @placeholder,
          class: @compact ? COMPACT_TEXTAREA : "w-full resize-y",
          data: {
            markdown_preview_target: "input",
            action: "keydown->submit-shortcut#submit"
          }
        ) %>
      </div>
      <div
        id="<%= @id %>_preview"
        role="tabpanel"
        aria-labelledby="<%= @id %>_preview_tab"
        hidden
        data-markdown-preview-target="previewPanel"
      >
        <p
          aria-live="polite"
          class="text-sm text-fg-muted"
          data-markdown-preview-target="status"
        ></p>
        <div data-markdown-preview-target="output"></div>
      </div>
      <% if @compact %>
        <div class="mt-2 flex items-center justify-between gap-2">
          <%= tablist %>
          <%= content %>
        </div>
      <% end %>
    </div>
  ERB

  sig do
    params(
      form: T.untyped,
      attribute: Symbol,
      id: String,
      rows: Integer,
      compact: T::Boolean,
      placeholder: T.nilable(String)
    ).void
  end
  def initialize(
    form:, attribute:, id:, rows:, compact: false, placeholder: nil
  )
    @form = form
    @attribute = attribute
    @id = id
    @rows = rows
    @compact = compact
    @placeholder = placeholder
  end

  private

  sig { returns(ActiveSupport::SafeBuffer) }
  def tablist
    tab_class = @compact ? COMPACT_TAB : DEFAULT_TAB
    list_class =
      if @compact
        "flex gap-0.5 rounded-md bg-surface-strong p-0.5"
      else
        "mb-2 flex gap-1"
      end
    content_tag(:div, role: "tablist", class: list_class) do
      safe_join([
        tab("write", "Write", true, tab_class),
        tab("preview", "Preview", false, tab_class)
      ])
    end
  end

  sig do
    params(
      name: String,
      label: String,
      selected: T::Boolean,
      tab_class: String
    ).returns(ActiveSupport::SafeBuffer)
  end
  def tab(name, label, selected, tab_class)
    content_tag(
      :button,
      label,
      type: "button",
      role: "tab",
      id: "#{@id}_#{name}_tab",
      class: tab_class,
      aria: {selected: selected.to_s, controls: "#{@id}_#{name}"},
      data: {
        markdown_preview_target: "#{name}Tab",
        action: "click->markdown-preview##{name}"
      }
    )
  end
end

# typed: true

class MarkdownEditorComponent < ApplicationComponent
  erb_template <<~ERB
    <div
      data-controller="markdown-preview"
      data-markdown-preview-url-value="<%= helpers.markdown_preview_path %>"
    >
      <div role="tablist" class="mb-2 flex gap-1">
        <button
          type="button"
          role="tab"
          id="<%= @id %>_write_tab"
          aria-selected="true"
          aria-controls="<%= @id %>_write"
          data-markdown-preview-target="writeTab"
          data-action="click->markdown-preview#write"
          class="px-3 py-1 text-sm border-b-2 border-blue-600 text-gray-900"
        >Write</button>
        <button
          type="button"
          role="tab"
          id="<%= @id %>_preview_tab"
          aria-selected="false"
          aria-controls="<%= @id %>_preview"
          data-markdown-preview-target="previewTab"
          data-action="click->markdown-preview#preview"
          class="
            px-3 py-1 text-sm border-b-2 border-transparent text-gray-500
          "
        >Preview</button>
      </div>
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
          class: "w-full resize-y",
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
        class="<%= @preview_min_height %>"
        data-markdown-preview-target="previewPanel"
      >
        <p
          aria-live="polite"
          class="text-sm text-gray-500"
          data-markdown-preview-target="status"
        ></p>
        <div data-markdown-preview-target="output"></div>
      </div>
    </div>
  ERB

  sig do
    params(
      form: T.untyped,
      attribute: Symbol,
      id: String,
      rows: Integer,
      preview_min_height: String
    ).void
  end
  def initialize(
    form:, attribute:, id:, rows:, preview_min_height: "min-h-78"
  )
    @form = form
    @attribute = attribute
    @id = id
    @rows = rows
    @preview_min_height = preview_min_height
  end
end

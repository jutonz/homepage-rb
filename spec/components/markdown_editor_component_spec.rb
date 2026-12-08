require "rails_helper"

RSpec.describe MarkdownEditorComponent, type: :component do
  def render_editor(id: "note_body", rows: 5, **options)
    comment = build_stubbed(:issues_comment, body: "Some text")
    view = vc_test_controller.view_context
    form = SimpleForm::FormBuilder.new(:comment, comment, view, {})
    render_inline(
      described_class.new(form:, attribute: :body, id:, rows:, **options)
    )
  end

  it "prefixes every id with the given id" do
    render_editor

    expect(page).to have_css("button#note_body_write_tab[role='tab']")
    expect(page).to have_css("button#note_body_preview_tab[role='tab']")
    expect(page).to have_css("#note_body_write[role='tabpanel']")
    expect(page).to have_css(
      "#note_body_preview[role='tabpanel']", visible: :all
    )
  end

  it "gives the preview panel the description height by default" do
    render_editor

    panel = page.find("#note_body_preview", visible: :all)
    expect(panel[:class]).to eq("min-h-78")
  end

  it "gives the preview panel the given minimum height" do
    render_editor(preview_min_height: "min-h-28")

    panel = page.find("#note_body_preview", visible: :all)
    expect(panel[:class]).to eq("min-h-28")
  end

  it "renders the textarea with the rows and the preview targets" do
    render_editor(rows: 7)

    area = page.find("textarea[name='comment[body]']")
    expect(area[:rows]).to eq("7")
    expect(area.value).to eq("Some text")
    expect(area[:"data-markdown-preview-target"]).to eq("input")
    expect(area[:"data-action"]).to eq("keydown->submit-shortcut#submit")
  end

  it "points the preview at the Markdown endpoint" do
    render_editor

    expect(page).to have_css(
      "div[data-controller='markdown-preview']" \
        "[data-markdown-preview-url-value='/markdown_preview']"
    )
  end
end

require "rails_helper"

RSpec.describe MarkdownEditorComponent, type: :component do
  def render_editor(id: "note_body", rows: 5, **options, &block)
    comment = build_stubbed(:issues_comment, body: "Some text")
    view = vc_test_controller.view_context
    form = SimpleForm::FormBuilder.new(:comment, comment, view, {})
    render_inline(
      described_class.new(form:, attribute: :body, id:, rows:, **options),
      &block
    )
  end

  it "prefixes every id with the given id" do
    render_editor

    expect(page).to have_css(
      "button#note_body_write_tab[role='tab']" \
        "[aria-controls='note_body_write']"
    )
    expect(page).to have_css(
      "button#note_body_preview_tab[role='tab']" \
        "[aria-controls='note_body_preview']"
    )
    expect(page).to have_css("#note_body_write[role='tabpanel']")
    expect(page).to have_css(
      "#note_body_preview[role='tabpanel']", visible: :all
    )
  end

  it "gives both default tabs the same classes and no panel height" do
    render_editor

    write = page.find("#note_body_write_tab")
    preview = page.find("#note_body_preview_tab")
    expect(write[:class]).to include("aria-selected:border-blue-600")
    expect(write[:class]).to eq(preview[:class])
    expect(write[:"aria-selected"]).to eq("true")
    expect(preview[:"aria-selected"]).to eq("false")
    expect(page.find("[role='tablist']")[:class]).to include("mb-2")
    expect(page.find("#note_body_preview", visible: :all)[:class]).to be_nil
  end

  it "ignores the content block in the default layout" do
    render_editor { "Submit controls" }

    expect(page).to have_css("#note_body_write textarea")
    expect(page).not_to have_text("Submit controls")
  end

  it "renders the compact layout with the content beside the toggle" do
    render_editor(compact: true) { "Submit controls" }

    tablist = page.find("[role='tablist']")
    expect(tablist[:class]).to include("bg-surface-strong")
    expect(tablist[:class]).not_to include("mb-2")
    tab = page.find("#note_body_write_tab")
    expect(tab[:class]).to include("aria-selected:bg-surface")
    expect(tab[:class]).not_to include("border-b-2")
    expect(tab[:"aria-selected"]).to eq("true")
    expect(page.find("#note_body_preview_tab")[:"aria-selected"])
      .to eq("false")
    row = page.find("div.justify-between")
    expect(row).to have_css("[role='tablist']")
    expect(row).to have_text("Submit controls")
    area = page.find("textarea[name='comment[body]']")
    expect(area[:class]).to include("border-0", "field-sizing-content")
    expect(area[:class]).not_to include("resize-y")
  end

  it "puts the given placeholder on the textarea" do
    render_editor(placeholder: "Leave a comment…")

    expect(page.find("textarea")[:placeholder]).to eq("Leave a comment…")
  end

  it "renders the textarea without a placeholder by default" do
    render_editor

    expect(page).to have_css("textarea[name='comment[body]']")
    expect(page.find("textarea")[:placeholder]).to be_nil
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

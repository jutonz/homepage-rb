require "rails_helper"

RSpec.describe Issues::CommentFormComponent, type: :component do
  it "renders a new Comment form that posts to the Issue's Comments" do
    issue = build_stubbed(:issue)
    comment = build(:issues_comment, issue:, body: nil)

    render_inline(described_class.new(comment:))

    form = page.find("form#new_comment")
    expect(form[:action]).to eq(issue_comments_path(issue))
    expect(form[:"data-controller"]).to eq("submit-shortcut")
    expect(page).to have_css(
      "textarea#new_comment_body[name='comment[body]'][rows='4']"
    )
    expect(page).to have_button("Comment")
    expect(page).not_to have_link("Cancel")
    expect(page).not_to have_css("p.text-red-600")
    expect(page).not_to have_css(".error_notification")
    expect(page).not_to have_css("turbo-frame")
  end

  it "uses ids of its own for the editor so two forms never collide" do
    issue = build_stubbed(:issue)
    comment = build_stubbed(:issues_comment, issue:)

    render_inline(described_class.new(comment:))

    dom_id = ActionView::RecordIdentifier.dom_id(comment)
    expect(page).to have_css("##{dom_id}_body_write_tab")
    expect(page).to have_css("##{dom_id}_body_preview", visible: :all)
    expect(page).not_to have_css("#new_comment_body_write_tab")
  end

  it "renders an edit form inside the Comment's frame with Save and Cancel" do
    comment = build_stubbed(:issues_comment, body: "Old text")

    render_inline(described_class.new(comment:))

    dom_id = ActionView::RecordIdentifier.dom_id(comment)
    expect(page).to have_css("turbo-frame##{dom_id} form")
    expect(page).to have_css(
      "form[action='#{issue_comment_path(comment.issue, comment)}']"
    )
    expect(page).to have_css(
      "input[name='_method'][value='patch']", visible: :all
    )
    expect(page).to have_field("comment[body]", with: "Old text")
    expect(page).to have_button("Save")
    expect(page).to have_link(
      "Cancel", href: issue_comment_path(comment.issue, comment)
    )
  end

  it "shows the full error messages" do
    comment = build(:issues_comment, issue: build_stubbed(:issue), body: "")
    comment.validate

    render_inline(described_class.new(comment:))

    expect(page).to have_text("Body can't be blank")
    expect(page).not_to have_text("Please review the problems below")
    expect(page).not_to have_css(".error_notification")
  end

  it "gives the preview panel a height that matches the editor" do
    comment = build(:issues_comment, issue: build_stubbed(:issue))

    render_inline(described_class.new(comment:))

    panel = page.find("#new_comment_body_preview", visible: :all)
    expect(panel[:class]).to eq("min-h-28")
  end

  it "wires the Markdown preview to the shared endpoint" do
    comment = build(:issues_comment, issue: build_stubbed(:issue), body: nil)

    render_inline(described_class.new(comment:))

    expect(page).to have_css(
      "div[data-controller='markdown-preview']" \
        "[data-markdown-preview-url-value='/markdown_preview']"
    )
    expect(page).to have_css(
      "textarea[data-action='keydown->submit-shortcut#submit']"
    )
  end
end

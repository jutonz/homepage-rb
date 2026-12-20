require "rails_helper"

RSpec.describe Issues::CommentFormComponent, type: :component do
  it "renders a new Comment form that posts to the Issue's Comments" do
    issue = build_stubbed(:issue)
    comment = build(:issues_comment, issue:, body: nil)

    render_inline(described_class.new(comment:))

    form = page.find("form#new_comment")
    expect(form[:action]).to eq(issue_comments_path(issue))
    expect(form[:"data-controller"]).to eq("submit-shortcut")
    expect(form[:"data-comment-draft"]).to eq("true")
    expect(form[:"data-comment-edit"]).to be_nil
    expect(page).to have_css(
      "textarea#new_comment_body[name='comment[body]'][rows='1']"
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
    expect(page.find("form")[:"data-comment-edit"]).to eq("true")
    expect(page).to have_no_css("form[data-comment-draft]")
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
    error = page.find("p", text: "Body can't be blank")
    expect(error[:class].split).to include(
      "text-red-600", "dark:text-red-400"
    )
    expect(page).not_to have_text("Please review the problems below")
    expect(page).not_to have_css(".error_notification")
  end

  it "renders the new form as a card with a round Comment button" do
    comment = build(:issues_comment, issue: build_stubbed(:issue), body: nil)

    render_inline(described_class.new(comment:))

    form = page.find("form#new_comment")
    expect(form[:class]).to include(
      "rounded-lg", "border-line", "bg-surface", "px-4", "py-3",
      "focus-within:border-sky-500"
    )
    area = page.find("textarea")
    expect(area[:placeholder]).to eq("Leave a comment…")
    button = page.find("button[type='submit']")
    expect(button[:"aria-label"]).to eq("Comment")
    expect(button[:title]).to eq("Comment")
    expect(button[:class]).to include("rounded-full", "bg-sky-500")
    expect(button[:class]).not_to include("button")
    expect(button).to have_css("svg[viewbox='0 0 20 20'][aria-hidden='true']")
    expect(page).to have_css("[role='tablist'].bg-surface-strong")
  end

  it "renders the edit form without card classes or a placeholder" do
    comment = build_stubbed(:issues_comment, body: "Old text")

    render_inline(described_class.new(comment:))

    form = page.find("form")
    expect(form[:class]).to eq("simple_form")
    expect(form[:"data-comment-draft"]).to be_nil
    expect(page.find("textarea")[:placeholder]).to be_nil
    save = page.find("input[type=submit][value=Save]")
    expect(save[:class]).to eq("button button--small")
    expect(page).to have_css("[role='tablist']")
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

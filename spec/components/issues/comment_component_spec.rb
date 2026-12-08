require "rails_helper"

RSpec.describe Issues::CommentComponent, type: :component do
  def dom_id(comment)
    ActionView::RecordIdentifier.dom_id(comment)
  end

  it "wraps the Comment in an item that holds a frame keyed by its id" do
    comment = build_stubbed(:issues_comment)

    render_inline(described_class.new(comment:))

    expect(page).to have_css(
      "li##{dom_id(comment)}_item turbo-frame##{dom_id(comment)}"
    )
  end

  it "renders the body as sanitized Markdown" do
    comment = build_stubbed(
      :issues_comment,
      body: "**bold** <script>alert(1)</script> [x](javascript:alert(1))"
    )

    render_inline(described_class.new(comment:))

    expect(page).to have_css(".prose strong", text: "bold")
    expect(page).not_to have_css("script", visible: :all)
    expect(page).not_to have_css("a[href^='javascript']")
  end

  it "shows the relative time and no edited marker or via" do
    time = 3.minutes.ago
    comment = build_stubbed(
      :issues_comment,
      created_at: time,
      updated_at: time,
      api_token_name: nil
    )

    render_inline(described_class.new(comment:))

    expect(page).to have_css("time", text: "3 minutes ago")
    expect(page).not_to have_text("edited")
    expect(page).not_to have_text("via")
  end

  it "shows edited and via when the Comment changed under a token" do
    comment = build_stubbed(
      :issues_comment,
      created_at: 1.hour.ago,
      updated_at: 1.minute.ago,
      api_token_name: "CLI"
    )

    render_inline(described_class.new(comment:))

    expect(page).to have_text("edited")
    expect(page).to have_text("via CLI")
  end

  it "links Edit inside the frame and asks before Delete" do
    comment = build_stubbed(:issues_comment)

    render_inline(described_class.new(comment:))

    edit = page.find("a[aria-label='Edit comment']")
    expect(edit.text).to eq("Edit")
    expect(edit[:href]).to eq(
      edit_issue_comment_path(comment.issue, comment)
    )
    path = issue_comment_path(comment.issue, comment)
    form = page.find("form[action='#{path}']")
    expect(form).to have_css(
      "input[name='_method'][value='delete']", visible: :all
    )
    expect(form[:"data-turbo-confirm"]).to eq("Delete this comment?")
    expect(form[:"data-turbo-frame"]).to eq("_top")
    expect(form).to have_button("Delete", class: "button")
    expect(page).to have_css("button[aria-label='Delete comment']")
  end
end

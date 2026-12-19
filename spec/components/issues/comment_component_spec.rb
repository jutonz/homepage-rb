require "rails_helper"

RSpec.describe Issues::CommentComponent, type: :component do
  def dom_id(comment)
    ActionView::RecordIdentifier.dom_id(comment)
  end

  it "renders outside a request with the same ids" do
    comment = create(:issues_comment)

    html = ApplicationController.render(
      described_class.new(comment:), layout: false
    )

    node = Capybara.string(html)
    expect(node).to have_css("li#comment_#{comment.id}_item")
    expect(node).to have_css("turbo-frame#comment_#{comment.id}")
    expect(described_class.item_id(comment)).to eq(
      "comment_#{comment.id}_item"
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

  it "shows the owner email, the time and no edited marker or via" do
    time = 3.minutes.ago
    user = build_stubbed(:user, email: "owner@example.com")
    issue = build_stubbed(:issue, user:)
    comment = build_stubbed(
      :issues_comment,
      issue:,
      created_at: time,
      updated_at: time,
      api_token_name: nil
    )

    render_inline(described_class.new(comment:))

    expect(page).to have_css(".font-medium", text: "owner@example.com")
    expect(page).to have_css("time", text: "3 minutes ago")
    expect(page).not_to have_text("edited")
    expect(page).not_to have_text("via")
  end

  it "shows edited and via beside the author when a token wrote it" do
    user = build_stubbed(:user, email: "owner@example.com")
    issue = build_stubbed(:issue, user:)
    comment = build_stubbed(
      :issues_comment,
      issue:,
      created_at: 1.hour.ago,
      updated_at: 1.minute.ago,
      api_token_name: "CLI"
    )

    render_inline(described_class.new(comment:))

    expect(page).to have_text("owner@example.com")
    expect(page).to have_text("edited")
    expect(page).to have_text("via CLI")
  end

  it "shows HTML-like author and token names as text" do
    user = build_stubbed(:user, email: "<b>x</b>@example.com")
    issue = build_stubbed(:issue, user:)
    comment = build_stubbed(
      :issues_comment, issue:, api_token_name: "<i>tok</i>"
    )

    render_inline(described_class.new(comment:))

    expect(page).to have_text("<b>x</b>@example.com")
    expect(page).to have_text("via <i>tok</i>")
    expect(page).not_to have_css("b, i")
  end

  it "draws the card on the item, outside the frame" do
    comment = build_stubbed(:issues_comment, body: "**bold** text")

    render_inline(described_class.new(comment:))

    item = page.find("li##{dom_id(comment)}_item")
    expect(item).to have_css(".prose strong", text: "bold")
    expect(item).to have_no_css(".prose.border, .prose .border")
    expect(item[:class].split).to include(
      "group", "border", "border-line", "rounded-lg", "bg-surface", "p-4"
    )
    expect(item).to have_css("turbo-frame##{dom_id(comment)}")
  end

  it "opens a menu from a Comment actions button that hides on hover" do
    comment = build_stubbed(:issues_comment)

    render_inline(described_class.new(comment:))

    button = page.find("button[aria-label='Comment actions']")
    expect(button[:type]).to eq("button")
    expect(button[:popovertarget]).to eq("#{dom_id(comment)}_actions")
    expect(button).to have_css("svg[aria-hidden='true']")
    expect(button[:class].split).to include(
      "[@media(hover:hover)]:opacity-0",
      "group-hover:opacity-100",
      "group-focus-within:opacity-100",
      "group-has-[:popover-open]:opacity-100"
    )
    expect(button[:class]).not_to match(/\b(hidden|invisible)\b/)
    menu = page.find("div##{dom_id(comment)}_actions", visible: :all)
    expect(menu[:popover]).not_to be_nil
    expect(menu[:class]).not_to include("anchor")
    expect(menu[:class].split).to include("[position-area:bottom_span-left]")
  end

  it "lists Edit then Delete in the menu, asking before Delete" do
    comment = build_stubbed(:issues_comment)

    render_inline(described_class.new(comment:))

    menu = page.find("##{dom_id(comment)}_actions", visible: :all)
    rows = menu.all("a, button", visible: :all)
    expect(rows.map(&:text)).to eq(["Edit", "Delete"])
    edit = menu.find("a[aria-label='Edit comment']", visible: :all)
    expect(edit[:href]).to eq(
      edit_issue_comment_path(comment.issue, comment)
    )
    expect(edit[:class]).not_to include("button")
    expect(edit[:class]).to include("text-fg-secondary")
    path = issue_comment_path(comment.issue, comment)
    form = menu.find("form[action='#{path}']", visible: :all)
    expect(form).to have_css(
      "input[name='_method'][value='delete']", visible: :all
    )
    expect(form[:"data-turbo-confirm"]).to eq("Delete this comment?")
    expect(form[:"data-turbo-frame"]).to eq("_top")
    delete = form.find("button[aria-label='Delete comment']", visible: :all)
    expect(delete[:class]).not_to match(/\bbutton\b/)
    expect(delete[:class]).to include("text-red-600")
  end
end

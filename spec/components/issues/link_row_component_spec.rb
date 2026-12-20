require "rails_helper"

RSpec.describe Issues::LinkRowComponent, type: :component do
  it "renders an item keyed by the link" do
    result = build_stubbed(:issues_link_result)
    issue = result.link.source_issue

    render_inline(described_class.new(issue:, result:))

    expect(page).to have_css(
      "li#issue_#{issue.id}_link_#{result.link.id}"
    )
    expect(described_class.target_id(issue:, link: result.link)).to eq(
      "issue_#{issue.id}_link_#{result.link.id}"
    )
  end

  it "gives one link a different id on each of its two Issues" do
    link = build_stubbed(:issues_link)
    source = link.source_issue
    target = link.target_issue
    outgoing = build_stubbed(
      :issues_link_result, link:, other_issue: target
    )
    incoming = build_stubbed(
      :issues_link_result, link:, other_issue: source
    )

    render_inline(described_class.new(issue: source, result: outgoing))
    source_id = page.find("li")[:id]
    render_inline(described_class.new(issue: target, result: incoming))
    target_id = page.find("li")[:id]

    expect(source_id).to eq("issue_#{source.id}_link_#{link.id}")
    expect(target_id).to eq("issue_#{target.id}_link_#{link.id}")
  end

  it "renders outside a request with the same id" do
    link = create(:issues_link)
    issue = link.source_issue
    result = Issues::LinksQuery.call(issue:).first

    html = ApplicationController.render(
      described_class.new(issue:, result:), layout: false
    )

    row = Capybara.string(html).find("li")
    expect(row[:id]).to eq("issue_#{issue.id}_link_#{link.id}")
  end

  it "links to the other issue with its identifier and title" do
    other = build_stubbed(:issue, title: "Disk full", number: 7)
    result = build_stubbed(:issues_link_result, other_issue: other)
    issue = result.link.source_issue

    render_inline(described_class.new(issue:, result:))

    anchor = page.find("li a")
    expect(anchor[:href]).to eq(issue_path(other))
    expect(anchor.text.squish).to eq("#{other.identifier} Disk full")
    expect(page).to have_css("li a span.text-fg-muted", text: other.identifier)
  end

  it "renders a × button that deletes the link after a confirm" do
    result = build_stubbed(:issues_link_result)
    issue = result.link.source_issue
    link = result.link
    other = result.other_issue

    render_inline(described_class.new(issue:, result:))

    form = page.find("li form")
    button = form.find("button")
    expect(form[:action]).to eq(issue_link_path(issue, link))
    expect(form[:"data-turbo-confirm"]).to eq(
      "Remove the link to #{other.identifier}?"
    )
    expect(page).to have_css(
      "form input[name='_method'][value='delete']", visible: :all
    )
    expect(button.text).to eq("×")
    expect(button[:"aria-label"]).to eq("Remove link to #{other.identifier}")
    expect(button[:title]).to eq("Remove link")
    expect(button[:class].split).to include(
      "shrink-0", "text-fg-subtle", "hover:text-fg"
    )
  end

  it "names the Remove button for the other Issue on the target side" do
    link = build_stubbed(:issues_link)
    result = build_stubbed(
      :issues_link_result, link:, other_issue: link.source_issue
    )

    render_inline(
      described_class.new(issue: link.target_issue, result:)
    )

    expect(page).to have_button(
      "Remove link to #{link.source_issue.identifier}"
    )
    expect(page.find("li form")[:"data-turbo-confirm"]).to eq(
      "Remove the link to #{link.source_issue.identifier}?"
    )
  end

  it "keeps the pill and the × at the right of a wrapping title" do
    other = build_stubbed(:issue, title: "A <b>long</b> title")
    result = build_stubbed(:issues_link_result, other_issue: other)

    render_inline(
      described_class.new(issue: result.link.source_issue, result:)
    )

    expect(page.find("li a")[:class].split).to include(
      "min-w-0", "break-words", "hover:underline"
    )
    expect(page.find("li a").text.squish).to include("A <b>long</b> title")
    expect(page).not_to have_css("li a b")
    expect(page.find("li > span")[:class].split).to include(
      "ml-auto", "shrink-0", "whitespace-nowrap"
    )
  end

  it "shows the Issue status of the other Issue as a pill" do
    other = build_stubbed(:issue, status: :done)
    result = build_stubbed(:issues_link_result, other_issue: other)
    issue = result.link.source_issue

    render_inline(described_class.new(issue:, result:))

    expect(page).to have_css("li", text: "Done")
  end

  it "shows an open Issue status as a pill" do
    other = build_stubbed(:issue, status: :backlog)
    result = build_stubbed(:issues_link_result, other_issue: other)
    issue = result.link.source_issue

    render_inline(described_class.new(issue:, result:))

    expect(page).to have_css("li", text: "Backlog")
  end
end

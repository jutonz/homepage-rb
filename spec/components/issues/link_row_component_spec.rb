require "rails_helper"

RSpec.describe Issues::LinkRowComponent, type: :component do
  it "renders an item keyed by the link" do
    result = build_stubbed(:issues_link_result)
    issue = result.link.source_issue

    render_inline(described_class.new(issue:, result:))

    expect(page).to have_css(
      "li##{ActionView::RecordIdentifier.dom_id(result.link)}"
    )
  end

  it "links to the other issue with its identifier and title" do
    other = build_stubbed(:issue, title: "Disk full", number: 7)
    result = build_stubbed(:issues_link_result, other_issue: other)
    issue = result.link.source_issue

    render_inline(described_class.new(issue:, result:))

    anchor = page.find("li a")
    expect(anchor[:href]).to eq(issue_path(other))
    expect(anchor.text.squish).to eq("#{other.identifier} Disk full")
    expect(page).to have_css("li a span.text-gray-500", text: other.identifier)
  end

  it "renders a Remove button that deletes the link" do
    result = build_stubbed(:issues_link_result)
    issue = result.link.source_issue
    link = result.link
    other = result.other_issue

    render_inline(described_class.new(issue:, result:))

    form = page.find("li form")
    button = form.find("button")
    expect(form[:action]).to eq(issue_link_path(issue, link))
    expect(page).to have_css(
      "form input[name='_method'][value='delete']", visible: :all
    )
    expect(button.text).to eq("Remove")
    expect(button[:"aria-label"]).to eq("Remove link to #{other.identifier}")
  end

  it "removes at once, with no confirmation" do
    result = build_stubbed(:issues_link_result)
    issue = result.link.source_issue

    render_inline(described_class.new(issue:, result:))

    expect(page).not_to have_css("[data-turbo-confirm]")
  end
end

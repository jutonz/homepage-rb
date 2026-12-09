require "rails_helper"

RSpec.describe Issues::TimelineComponent, type: :component do
  it "renders a headed section with the form after the list" do
    issue = build_stubbed(:issue)
    items = [build_stubbed(:issues_activity_entry, issue:)]
    allow(Issues::TimelineQuery).to receive(:call).with(issue:)
      .and_return(items)

    render_inline(described_class.new(issue:))

    expect(page).to have_css("section#issue_timeline > h2", text: "Timeline")
    expect(page).to have_css("section#issue_timeline ol > li", count: 1)
    expect(page).to have_css("section#issue_timeline form#new_comment")
    expect(page.native.to_html).to match(/<ol.*<form/m)
  end

  it "shows No activity yet. for an empty Timeline" do
    issue = build_stubbed(:issue)
    allow(Issues::TimelineQuery).to receive(:call).with(issue:)
      .and_return([])

    render_inline(described_class.new(issue:))

    expect(page).to have_text("No activity yet.")
    expect(page).not_to have_css("ol")
    expect(page).to have_css("form#new_comment")
    expect(page.native.to_html).to match(/No activity yet\..*<form/m)
  end

  it "shows no empty message once the Timeline holds an item" do
    issue = build_stubbed(:issue)
    allow(Issues::TimelineQuery).to receive(:call).with(issue:)
      .and_return([build_stubbed(:issues_comment, issue:)])

    render_inline(described_class.new(issue:))

    expect(page).not_to have_text("No activity yet.")
  end

  it "renders each item with its own component, in the given order" do
    issue = build_stubbed(:issue)
    entry = build_stubbed(:issues_activity_entry, issue:)
    comment = build_stubbed(:issues_comment, issue:, body: "Hello there")
    allow(Issues::TimelineQuery).to receive(:call).with(issue:)
      .and_return([entry, comment])

    render_inline(described_class.new(issue:))

    items = page.all("ol > li").map { it.text.squish }
    expect(items.first).to start_with("Changed the status")
    expect(items.last).to include("Hello there")
    expect(page).to have_css("ol > li turbo-frame", count: 1)
    expect(page.all("ol > li").last).to have_no_css("> svg")
  end

  it "shows the errors of a refused Comment in the form" do
    issue = build_stubbed(:issue)
    comment = build(:issues_comment, issue:, body: "")
    comment.validate
    allow(Issues::TimelineQuery).to receive(:call).with(issue:)
      .and_return([])

    render_inline(described_class.new(issue:, comment:))

    expect(page).to have_css("form#new_comment", text: "Body can't be blank")
  end
end

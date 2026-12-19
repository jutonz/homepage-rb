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
    list = page.find("section#issue_timeline ol")
    expect(list[:id]).to eq("timeline_issue_#{issue.id}")
    expect(list[:id]).to eq(described_class.list_id(issue))
    expect(list[:hidden]).to be_nil
    expect(list[:class]).to include("not-has-[>li]:hidden")
    expect(page).to have_css("section#issue_timeline form#new_comment")
    expect(page.native.to_html).to match(/<ol.*<form/m)
  end

  it "shows No activity yet. for an empty Timeline" do
    issue = build_stubbed(:issue)
    allow(Issues::TimelineQuery).to receive(:call).with(issue:)
      .and_return([])

    render_inline(described_class.new(issue:))

    expect(page).to have_text("No activity yet.")
    list = page.find("ol#timeline_issue_#{issue.id}", visible: :all)
    expect(list[:hidden]).to be_nil
    expect(list[:class]).to include("not-has-[>li]:hidden")
    expect(list).to have_no_css("li", visible: :all)
    empty = page.find("p", text: "No activity yet.")
    expect(empty[:class]).to include("[&:has(+ol>li)]:hidden")
    expect(page.native.to_html).to match(/No activity yet\..*<ol/m)
    expect(page).to have_css("form#new_comment")
    expect(page.native.to_html).to match(/No activity yet\..*<form/m)
  end

  it "shows no empty message once the Timeline holds an item" do
    issue = build_stubbed(:issue)
    allow(Issues::TimelineQuery).to receive(:call).with(issue:)
      .and_return([build_stubbed(:issues_comment, issue:)])

    render_inline(described_class.new(issue:))

    expect(page).to have_css("ol > li", count: 1)
    expect(page).to have_css("p", text: "No activity yet.", visible: :all)
    expect(page.find("ol").native.previous_element.name).to eq("p")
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

  it "renders outside a request with the list id of its Issue" do
    issue = create(:issue)
    comment = create(:issues_comment, issue:)

    html = ApplicationController.render(
      described_class.new(issue:), layout: false
    )

    expect(Capybara.string(html)).to have_css(
      "section#issue_timeline " \
        "ol#timeline_issue_#{issue.id} > li#comment_#{comment.id}_item",
      count: 1
    )
  end
end

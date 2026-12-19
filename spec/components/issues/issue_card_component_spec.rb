require "rails_helper"

RSpec.describe Issues::IssueCardComponent, type: :component do
  it "carries its id on the element with the issue role" do
    issue = build_stubbed(:issue, labels: [])

    render_inline(described_class.new(issue:))

    card = page.find("[data-role=issue]")
    expect(card[:id]).to eq("card_issue_#{issue.id}")
    expect(card[:id]).to eq(described_class.target_id(issue))
  end

  it "keeps the link, drag and move attributes of a Board card" do
    project = build_stubbed(:issues_project, key: "P1")
    issue = build_stubbed(
      :issue, project:, number: 1, title: "<b>&", labels: []
    )

    render_inline(described_class.new(issue:))

    card = page.find("a[data-role=issue]")
    expect(card["data-issue-id"]).to eq(issue.id.to_s)
    expect(card["data-position-url"]).to eq(issue_position_path(issue))
    expect(card[:href]).to eq(issue_path(issue))
    expect(card[:draggable]).to eq("false")
    expect(card.text.squish).to eq("P1-1 <b>&")
    expect(card).to have_css("span.text-fg-muted", text: "P1-1")
    expect(card).not_to have_css("b")
    expect(card).not_to have_css("ul")
  end

  it "carries its identifier and Branch name for the copy chords" do
    project = build_stubbed(:issues_project, key: %(A&"<b>))
    issue = build_stubbed(:issue, project:, number: 7, labels: [])

    render_inline(described_class.new(issue:))

    card = page.find("[data-role=issue]")
    expect(card["data-issue-identifier"]).to eq(issue.identifier)
    expect(card["data-branch-name"]).to eq(issue.branch_name)
  end

  it "shows its Labels after the title" do
    bug = build_stubbed(:issues_label, name: "Bug")
    issue = build_stubbed(:issue, labels: [bug])

    render_inline(described_class.new(issue:))

    expect(page).to have_css(
      "[data-role=issue] ul[aria-label=Labels] li", text: "Bug"
    )
  end

  it "renders outside a request with the same markup" do
    project = build_stubbed(:issues_project, key: "P1")
    issue = build_stubbed(
      :issue, project:, number: 1, title: "<b>&", labels: []
    )

    html = ApplicationController.render(
      described_class.new(issue:), layout: false
    )

    card = Capybara.string(html).find("a[data-role=issue]")
    expect(card[:id]).to eq("card_issue_#{issue.id}")
    expect(card[:href]).to eq("/issues/#{issue.to_param}")
    expect(card["data-issue-id"]).to eq(issue.id.to_s)
    expect(card["data-position-url"]).to eq(issue_position_path(issue))
    expect(card[:draggable]).to eq("false")
    expect(card.text.squish).to eq("P1-1 <b>&")
  end

  it "shows the Blocked indicator and hidden text for open blockers" do
    issue = build_stubbed(:issue, labels: [])
    blocker = build_stubbed(:issue)

    render_inline(described_class.new(issue:, blockers: [blocker]))

    card = page.find("[data-role=issue]")
    expect(card).to have_css("[data-role=blocked-indicator]")
    expect(card).to have_css(
      "[data-role=blocked-text]",
      text: ", blocked by 1 open Issue",
      visible: :all
    )
    blocked_text = card.find("[data-role=blocked-text]", visible: :all)
    expect(blocked_text[:class].split)
      .to include("[clip-path:inset(50%)]", "text-[0px]")
  end

  it "shows no Blocked indicator without blockers" do
    issue = build_stubbed(:issue, labels: [])

    render_inline(described_class.new(issue:))

    expect(page).to have_css("[data-role=issue]")
    expect(page).to have_no_css("[data-role=blocked-indicator]")
    expect(page).to have_no_css("[data-role=blocked-text]", visible: :all)
  end

  it "shows the ring before the identifier and the Sub-issues text" do
    project = build_stubbed(:issues_project, key: "P1")
    issue = build_stubbed(:issue, project:, number: 1, labels: [])
    done = build_stubbed(:issue, project:, status: :done)
    open = build_stubbed(:issue, project:)

    render_inline(described_class.new(issue:, sub_issues: [done, open]))

    card = page.find("[data-role=issue]")
    expect(card).to have_css("[data-role=sub-issue-progress]")
    expect(card).to have_css(
      "[data-role=sub-issues-text]",
      text: ", 1 of 2 Sub-issues closed",
      visible: :all
    )
    sub_issues_text = card.find("[data-role=sub-issues-text]", visible: :all)
    expect(sub_issues_text[:class].split)
      .to include("[clip-path:inset(50%)]", "text-[0px]")
    order = card.all(
      "[data-role=sub-issue-progress], span.text-fg-muted", visible: :all
    ).map { it["data-role"] || it.text }
    expect(order).to eq(["sub-issue-progress", "P1-1"])
    expect(card).not_to have_css("[tabindex]")
    expect(page).to have_css("a[data-role=issue]", count: 1)
  end

  it "puts the Blocked indicator first and the blocked text before " \
    "the Sub-issues text" do
    issue = build_stubbed(:issue, labels: [])
    blocker = build_stubbed(:issue)
    sub_issue = build_stubbed(:issue)

    render_inline(
      described_class.new(issue:, blockers: [blocker], sub_issues: [sub_issue])
    )

    card = page.find("[data-role=issue]")
    marks = card.all(
      "[data-role=blocked-indicator], [data-role=sub-issue-progress]"
    ).map { it["data-role"] }
    expect(marks).to eq(%w[blocked-indicator sub-issue-progress])
    texts = card.all(
      "[data-role=blocked-text], [data-role=sub-issues-text]", visible: :all
    ).map { it.text(:all) }
    expect(texts).to eq(
      [", blocked by 1 open Issue", ", 0 of 1 Sub-issues closed"]
    )
  end

  it "keeps the plural wording for a single Sub-issue" do
    issue = build_stubbed(:issue, labels: [])
    sub_issue = build_stubbed(:issue, status: :done)

    render_inline(described_class.new(issue:, sub_issues: [sub_issue]))

    expect(page.find("[data-role=sub-issues-text]", visible: :all).text(:all))
      .to eq(", 1 of 1 Sub-issues closed")
  end

  it "counts Cancelled Sub-issues as closed in the text" do
    issue = build_stubbed(:issue, labels: [])
    cancelled = build_stubbed(:issue, status: :cancelled)
    review = build_stubbed(:issue, status: :in_review)

    render_inline(
      described_class.new(issue:, sub_issues: [cancelled, review])
    )

    expect(page.find("[data-role=sub-issues-text]", visible: :all).text(:all))
      .to eq(", 1 of 2 Sub-issues closed")
  end

  it "shows no ring and no Sub-issues text without Sub-issues" do
    issue = build_stubbed(:issue, labels: [])

    render_inline(described_class.new(issue:))

    expect(page).to have_css("[data-role=issue]")
    expect(page).to have_no_css("[data-role=sub-issue-progress]")
    expect(page).to have_no_css("[data-role=sub-issues-text]", visible: :all)
  end

  it "shows a Parent title with markup as plain text in its name" do
    issue = build_stubbed(:issue, title: "<b>&", labels: [])
    sub_issue = build_stubbed(:issue)

    render_inline(described_class.new(issue:, sub_issues: [sub_issue]))

    card = page.find("[data-role=issue]")
    expect(card.text(:all).squish).to include("<b>&, 0 of 1 Sub-issues closed")
    expect(card).not_to have_css("b", visible: :all)
  end
end

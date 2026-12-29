require "rails_helper"

RSpec.describe Issues::ActivityEntryComponent, type: :component do
  def sentence
    page.find("li").text.squish
  end

  def icon_path_start
    d = page.find("li > svg path", match: :first)[:d].squish
    d[/\AM[\d. ]+/].strip
  end

  it "carries its id on the item" do
    entry = build_stubbed(:issues_activity_entry)

    render_inline(described_class.new(entry:))

    expect(page.find("li")[:id]).to eq("activity_entry_#{entry.id}")
    expect(page.find("li")[:id]).to eq(described_class.target_id(entry))
  end

  it "renders outside a request with the same id" do
    entry = create(:issues_activity_entry)

    html = ApplicationController.render(
      described_class.new(entry:), layout: false
    )

    expect(Capybara.string(html).find("li")[:id]).to eq(
      "activity_entry_#{entry.id}"
    )
  end

  it "reads a creation as a sentence with an icon and a relative time" do
    entry = build_stubbed(
      :issues_activity_entry, :created, created_at: 2.hours.ago
    )

    render_inline(described_class.new(entry:))

    expect(sentence).to start_with("Created the Issue")
    expect(sentence).to end_with("ago")
    expect(sentence).not_to include("via")
    expect(page).to have_css("li > svg[aria-hidden=true]")
    expect(page).to have_css("li time[data-controller=local-time]")
  end

  it "names the token that created the Issue" do
    entry = build_stubbed(
      :issues_activity_entry, :created, api_token_name: "CLI"
    )

    render_inline(described_class.new(entry:))

    expect(sentence).to include("Created the Issue")
    expect(sentence).to end_with("via CLI")
  end

  it "reads a status change as a sentence" do
    entry = build_stubbed(
      :issues_activity_entry, from_value: "Ready", to_value: "In Progress"
    )

    render_inline(described_class.new(entry:))

    expect(sentence).to start_with(
      "Changed the status from Ready to In Progress"
    )
  end

  it "reads a first PR URL as set, with the URL as a link" do
    entry = build_stubbed(:issues_activity_entry, :pr_url_changed)

    render_inline(described_class.new(entry:))

    expect(sentence).to start_with(
      "Set the PR URL to https://github.com/o/r/pull/1"
    )
    link = page.find("li a")
    expect(link[:href]).to eq("https://github.com/o/r/pull/1")
    expect(link[:target]).to eq("_blank")
    expect(link[:rel]).to eq("noopener noreferrer")
    expect(link[:class].split).to include(
      "text-blue-600",
      "dark:text-blue-400",
      "hover:text-blue-800",
      "dark:hover:text-blue-300"
    )
  end

  it "reads a changed PR URL with both URLs as links" do
    entry = build_stubbed(
      :issues_activity_entry,
      :pr_url_changed,
      from_value: "https://x.test/1",
      to_value: "https://x.test/2"
    )

    render_inline(described_class.new(entry:))

    expect(sentence).to start_with(
      "Changed the PR URL from https://x.test/1 to https://x.test/2"
    )
    hrefs = page.all("li a").map { it[:href] }
    expect(hrefs).to eq(%w[https://x.test/1 https://x.test/2])
  end

  it "reads a cleared PR URL as removed, naming the old URL" do
    entry = build_stubbed(
      :issues_activity_entry,
      :pr_url_changed,
      from_value: "https://x.test/1",
      to_value: nil
    )

    render_inline(described_class.new(entry:))

    expect(sentence).to start_with("Removed the PR URL https://x.test/1")
    expect(page.all("li a").map { it[:href] }).to eq(%w[https://x.test/1])
  end

  it "reads an added link and links the identifier to the Issue" do
    other = build_stubbed(:issue)
    entry = build_stubbed(
      :issues_activity_entry,
      :link_added,
      link_reading: "Blocks",
      other_issue: other,
      other_issue_identifier: "OLD-3"
    )

    render_inline(described_class.new(entry:))

    expect(sentence).to start_with("Added a Blocks link to OLD-3")
    link = page.find("li a")
    expect(link.text).to eq("OLD-3")
    expect(link[:href]).to eq(issue_path(other.id))
    expect(link[:class].split).to include(
      "text-blue-600",
      "dark:text-blue-400",
      "hover:text-blue-800",
      "dark:hover:text-blue-300"
    )
  end

  it "reads a removed link as plain text once the other Issue is gone" do
    entry = build_stubbed(
      :issues_activity_entry,
      :link_removed,
      link_reading: "Blocked by",
      other_issue: nil,
      other_issue_identifier: "HOME-2"
    )

    render_inline(described_class.new(entry:))

    expect(sentence).to start_with("Removed a Blocked by link to HOME-2")
    expect(page).not_to have_css("li a")
  end

  it "reads a first parent as set" do
    entry = build_stubbed(:issues_activity_entry, :parent_changed)

    render_inline(described_class.new(entry:))

    expect(sentence).to start_with("Set the parent to WEB-3")
    expect(page).not_to have_css("li a")
  end

  it "reads a changed parent with both identifiers" do
    entry = build_stubbed(
      :issues_activity_entry,
      :parent_changed,
      from_value: "WEB-3",
      to_value: "WEB-4"
    )

    render_inline(described_class.new(entry:))

    expect(sentence).to start_with("Changed the parent from WEB-3 to WEB-4")
  end

  it "reads a removed parent, naming the old identifier" do
    entry = build_stubbed(
      :issues_activity_entry,
      :parent_changed,
      from_value: "WEB-3",
      to_value: nil,
      api_token_name: "CLI"
    )

    render_inline(described_class.new(entry:))

    expect(sentence).to start_with("Removed the parent WEB-3")
    expect(sentence).to end_with("via CLI")
  end

  it "shows the relative time and via name when present" do
    entry = build_stubbed(
      :issues_activity_entry,
      created_at: 3.minutes.ago,
      api_token_name: "CLI"
    )

    render_inline(described_class.new(entry:))

    expect(page).to have_css("li time", text: "3 minutes ago")
    expect(page).to have_css("li > span", text: "Changed the status")
    expect(sentence).to end_with("via CLI")
  end

  it "shows no via when there is no token name" do
    entry = build_stubbed(:issues_activity_entry, api_token_name: nil)

    render_inline(described_class.new(entry:))

    expect(sentence).not_to include("via")
  end

  it "escapes markup in a copied value" do
    entry = build_stubbed(
      :issues_activity_entry, from_value: "<b>x</b>", api_token_name: "<i>"
    )

    render_inline(described_class.new(entry:))

    expect(page).not_to have_css("li b, li i")
    expect(sentence).to include("<b>x</b>", "via <i>")
  end

  icon_cases = [
    ["a status change", "M10.47 2.22", [], {}],
    ["a first PR URL", "M4.78 4.97", [:pr_url_changed], {}],
    [
      "an added Blocks link",
      "M8.914 6.025",
      [:link_added],
      {link_reading: "Blocks"}
    ],
    [
      "a removed Blocks link",
      "M3.28 2.22",
      [:link_removed],
      {link_reading: "Blocks"}
    ],
    ["a first parent", "M14 13.25", [:parent_changed], {}],
    ["a creation", "M7.25 2.75", [:created], {}]
  ]

  icon_cases.each do |description, path, traits, attributes|
    it "shows the matching icon for #{description}" do
      entry = build_stubbed(:issues_activity_entry, *traits, **attributes)

      render_inline(described_class.new(entry:))

      expect(icon_path_start).to eq(path)
    end
  end

  Issues::ActivityEntry.kinds.each_key do |kind|
    it "keeps the #{kind} icon decorative and titleless" do
      entry = build_stubbed(:issues_activity_entry, kind:)

      render_inline(described_class.new(entry:))

      expect(page).to have_css("li > svg[aria-hidden='true']", count: 1)
      expect(page).to have_no_css("li svg title")
    end
  end

  it "puts the icon before the sentence" do
    entry = build_stubbed(:issues_activity_entry, :pr_url_changed)

    render_inline(described_class.new(entry:))

    expect(page.find("li").first(:xpath, "./*")).to eq(page.find("li > svg"))
  end

  it "keeps the via name beside the icon" do
    entry = build_stubbed(
      :issues_activity_entry, :pr_url_changed, api_token_name: "CLI"
    )

    render_inline(described_class.new(entry:))

    expect(page).to have_css("li > svg")
    expect(sentence).to end_with("via CLI")
  end

  it "shows the icon before the plain identifier of a deleted Issue" do
    entry = build_stubbed(
      :issues_activity_entry,
      :link_added,
      other_issue: nil,
      other_issue_identifier: "HOME-2"
    )

    render_inline(described_class.new(entry:))

    expect(icon_path_start).to eq("M8.914 6.025")
    expect(sentence).to start_with("Added a Blocks link to HOME-2")
  end

  it "raises for a kind that has no icon" do
    entry = build_stubbed(:issues_activity_entry)
    entry.kind = "bogus"

    expect { render_inline(described_class.new(entry:)) }
      .to raise_error(ArgumentError, "No icon for kind bogus")
  end
end

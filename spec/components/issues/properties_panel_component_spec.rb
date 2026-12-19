require "rails_helper"

RSpec.describe Issues::PropertiesPanelComponent, type: :component do
  def render_panel(issue)
    render_inline(described_class.new(issue:))
  end

  def pull_request_section
    page.find("h2", text: "Pull request", exact_text: true)
      .ancestor("section")
  end

  def project_section
    page.find("h2", text: "Project", exact_text: true).ancestor("section")
  end

  def headings
    page.all("aside section h2").map { it.text.squish }
  end

  it "names the panel and shows six headings in order" do
    issue = build_stubbed(:issue)

    render_panel(issue)

    expect(page).to have_css(
      "aside#issue_properties[aria-label='Properties panel']"
    )
    expect(headings).to eq(
      ["Status", "Project", "Parent", "Labels", "Pull request", "Branch"]
    )
  end

  def parent_section
    page.find("h2", text: "Parent", exact_text: true).ancestor("section")
  end

  it "names the id of the box that holds it for one Issue" do
    issue = build_stubbed(:issue)
    other = build_stubbed(:issue)

    render_panel(issue)

    expect(page).to have_css("aside#issue_properties", count: 1)
    expect(described_class.container_id(issue)).to eq(
      "properties_issue_#{issue.id}"
    )
    expect(described_class.container_id(other)).not_to eq(
      described_class.container_id(issue)
    )
  end

  it "shows None and no Remove parent button without a parent" do
    issue = build_stubbed(:issue)

    render_panel(issue)

    expect(parent_section).to have_css("p", text: "None")
    expect(parent_section).not_to have_button("Remove parent")
    expect(parent_section).not_to have_link
  end

  it "shows the parent as one link with its title, and a Remove button" do
    project = build_stubbed(:issues_project, key: "WEB")
    parent = build_stubbed(:issue, project:, number: 4, title: "Big <b>one</b>")
    issue = build_stubbed(:issue, project:, parent:)

    render_panel(issue)

    expect(parent_section).to have_link(
      "WEB-4 Big <b>one</b>", href: issue_path(parent), count: 1
    )
    expect(parent_section).not_to have_css("b")
    expect(parent_section).not_to have_text("None")
    form = parent_section.find("form[action='#{issue_parent_path(issue)}']")
    expect(form[:method]).to eq("post")
    expect(form).to have_css(
      "input[name='_method'][value='delete']", visible: :all
    )
    expect(form).to have_button("Remove parent")
  end

  it "shows an Add parent button that opens the palette mode" do
    issue = build_stubbed(:issue)

    render_panel(issue)

    button = parent_section.find("button", text: "Add parent")
    expect(button[:type]).to eq("button")
    expect(button[:commandfor]).to eq(
      Issues::KeyboardShortcutsComponent::PALETTE_ID
    )
    expect(button[:command]).to eq("--add-parent")
    expect(parent_section).not_to have_button("Change parent")
    expect(parent_section).not_to have_css(
      "input, turbo-frame, form[method=get]"
    )
  end

  it "shows a Change parent button and Remove parent for a parent" do
    parent = build_stubbed(:issue)
    issue = build_stubbed(:issue, project: parent.project, parent:)

    render_panel(issue)

    button = parent_section.find("button", text: "Change parent")
    expect(button[:command]).to eq("--add-parent")
    expect(parent_section).not_to have_button("Add parent")
    expect(parent_section).to have_button("Remove parent")
    expect(parent_section).not_to have_css("input[type=search]")
  end

  it "shows the status pill as the Status menu trigger" do
    issue = build_stubbed(:issue, status: :in_progress)

    render_panel(issue)

    status = page.all("aside section")[0]
    expect(status).to have_css("h2", text: "Status")
    expect(status).to have_css(
      "button[aria-label='Change status'] span.rounded-full",
      text: "In Progress"
    )
    expect(status).not_to have_link
    expect(status).not_to have_text("None")
  end

  it "shows only the project link in the Project section" do
    project = build_stubbed(:issues_project, name: "<b>Web</b>")
    issue = build_stubbed(:issue, project:)

    render_panel(issue)

    section = page.all("aside section")[1]
    expect(section).to have_css("h2", text: "Project")
    expect(section).to have_link("<b>Web</b>", href: project_path(project))
    expect(section).to have_css("a", count: 1)
    expect(section).not_to have_css("b")
    expect(section).not_to have_css("span")
    expect(section).not_to have_text("None")
  end

  it "shows one pill per label" do
    issue = create(:issue, :with_labels, pr_url: nil)

    render_panel(issue)

    pills = page.all("ul[aria-label='Labels'] li")
    expect(pills.map { it.text.squish }).to eq(%w[Bug Chore])
    expect(page).to have_css("section p", text: "None", count: 2)
  end

  it "shows a muted None and no pills without labels, parent or PR URL" do
    issue = build_stubbed(:issue, pr_url: nil)

    render_panel(issue)

    expect(page).to have_css("section p.text-fg-muted", text: "None", count: 3)
    expect(page).not_to have_css("ul")
    expect(pull_request_section).to have_css("p", text: "None")
    expect(pull_request_section).not_to have_css("a")
  end

  it "shows the PR number as a link in a new tab" do
    url = "https://github.com/o/r/pull/1212"
    issue = build_stubbed(:issue, pr_url: url)

    render_panel(issue)

    expect(pull_request_section).to have_css(
      "a[href='#{url}'][target='_blank']" \
      "[rel='noopener noreferrer']:not([aria-label])",
      text: "#1212",
      exact_text: true
    )
    expect(pull_request_section).not_to have_text("None")
  end

  it "shows Pull request as a link for a URL with no GitHub number" do
    url = "https://gitlab.com/o/r/-/merge_requests/12"
    issue = build_stubbed(:issue, pr_url: url)

    render_panel(issue)

    expect(pull_request_section).to have_css(
      "a[href='#{url}'][target='_blank']" \
      "[rel='noopener noreferrer']",
      text: "Pull request",
      exact_text: true
    )
  end

  it "shows Pull request as a link for a URL that URI.parse rejects" do
    url = "https://a b.com/o/r/pull/12"
    issue = build_stubbed(:issue, pr_url: url)

    render_panel(issue)

    expect(pull_request_section).to have_css(
      "a[href='#{url}'][target='_blank']" \
      "[rel='noopener noreferrer']",
      text: "Pull request",
      exact_text: true
    )
  end

  it "shows the branch name in small monospace with a copy button" do
    issue = build_stubbed(:issue)

    render_panel(issue)

    branch = issue.branch_name
    expect(page).to have_css(
      "[data-role=branch-name] code.font-mono.text-sm" \
      ".max-w-full.break-words",
      text: branch,
      exact_text: true
    )
    expect(page).to have_css(
      "[data-role=branch-name] [data-controller=copy]" \
      "[data-copy-value-value='#{branch}'] " \
      "button[aria-label='Copy branch name'][title='Copy branch name']"
    )
  end

  it "sets headings and links in one text size, links in blue" do
    issue = build_stubbed(:issue, :with_pr_url)

    render_panel(issue)

    page.all("aside section h2").each do |heading|
      expect(heading[:class].split).to include("text-sm")
    end
    [project_section, pull_request_section].each do |section|
      expect(section.find("a")[:class].split)
        .to include("text-sm", "text-blue-600", "hover:text-blue-800")
    end
  end

  it "holds no form, input or edit control outside Status and Parent" do
    issue = build_stubbed(:issue, :with_pr_url)

    render_panel(issue)

    expect(page).to have_css("aside section", count: 6)
    others = page.all("aside section").reject do |section|
      %w[Parent Status].any? do |name|
        section.has_css?("h2", text: name, exact_text: true)
      end
    end
    expect(others.size).to eq(4)
    others.each do |section|
      next if section.has_css?("h2", text: "Labels", exact_text: true)

      expect(section).not_to have_css("form, input, select, textarea")
    end
    expect(parent_section).to have_button("Add parent")
    expect(parent_section).not_to have_css("input")
    expect(page).not_to have_link("Edit")
  end

  it "puts the Label menu trigger by the heading and pills below" do
    issue = create(:issue, :with_labels)

    render_panel(issue)

    section = page.find("h2", text: "Labels", exact_text: true)
      .ancestor("section")
    expect(section).to have_css(
      "div.flex > h2 + button[aria-label='Change labels']"
    )
    expect(section).to have_css("div.flex + #issue_labels li")
    expect(section).to have_no_css("#issue_labels button")
    expect(section).to have_css(
      "[data-controller='label-menu']", visible: :all
    )
  end

  it "keeps the trigger by the heading when no Label is attached" do
    issue = build_stubbed(:issue)

    render_panel(issue)

    section = page.find("h2", text: "Labels", exact_text: true)
      .ancestor("section")
    expect(section).to have_css(
      "div.flex > h2 + button[aria-label='Change labels']"
    )
    expect(section).to have_css("div.flex + #issue_labels", text: "None")
  end

  it "loads the labels once" do
    issue = build_stubbed(:issue)
    relation = double("labels", to_a: [])
    allow(issue).to receive(:labels).and_return(relation)

    render_inline(described_class.new(issue:))

    expect(relation).to have_received(:to_a).once
  end

  it "renders outside a request with its id" do
    issue = build_stubbed(:issue)

    html = ApplicationController.render(
      described_class.new(issue:), layout: false
    )

    expect(Capybara.string(html)).to have_css(
      "aside#issue_properties[aria-label='Properties panel']", count: 1
    )
  end
end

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

  it "names the panel and shows five headings in order" do
    issue = build_stubbed(:issue)

    render_panel(issue)

    expect(page).to have_css("aside[aria-label='Properties panel']")
    expect(headings).to eq(
      ["Status", "Project", "Labels", "Pull request", "Branch"]
    )
  end

  it "shows only the status pill in the Status section" do
    issue = build_stubbed(:issue, status: :in_progress)

    render_panel(issue)

    status = page.all("aside section")[0]
    expect(status).to have_css("h2", text: "Status")
    expect(status).to have_css("span", text: "In Progress")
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
    expect(page).to have_css("section p", text: "None", count: 1)
  end

  it "shows a muted None and no pills without labels or a PR URL" do
    issue = build_stubbed(:issue, pr_url: nil)

    render_panel(issue)

    expect(page).to have_css("section p.text-gray-500", text: "None", count: 2)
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

  it "holds no form, input or edit control" do
    issue = build_stubbed(:issue, :with_pr_url)

    render_panel(issue)

    expect(page).to have_css("aside section", count: 5)
    expect(page).not_to have_css("form, input, select, textarea")
    expect(page).not_to have_link("Edit")
  end

  it "loads the labels once" do
    issue = build_stubbed(:issue)
    relation = double("labels", to_a: [])
    allow(issue).to receive(:labels).and_return(relation)

    render_inline(described_class.new(issue:))

    expect(relation).to have_received(:to_a).once
  end
end

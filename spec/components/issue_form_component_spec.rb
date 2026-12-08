require "rails_helper"

RSpec.describe IssueFormComponent, type: :component do
  it "renders the title field, description editor, and submit button" do
    issue = build(:issue, :detached)
    component = described_class.new(issue:, labels: [])

    render_inline(component)

    action = project_issues_path(issue.project)
    expect(page).to have_css("form[action='#{action}']")
    expect(page).to have_field("Title")
    expect(page).to have_css("input#issue_title[autofocus]")
    expect(page).to have_css("label", text: "Description")
    expect(page).to have_css(
      "textarea#issue_description[name='issue[description]'][rows='12']"
    )
    expect(page).not_to have_css("trix-editor")
    expect(page).to have_button("Create Issue")
  end

  it "marks the title as required" do
    issue = build(:issue, :detached)

    render_inline(described_class.new(issue:, labels: []))

    expect(page).to have_css("label.required", text: "Title")
  end

  it "shows Write and Preview tabs with the Write tab selected" do
    issue = build(:issue, :detached)

    render_inline(described_class.new(issue:, labels: []))

    expect(page).to have_css("[role='tablist'] [role='tab']", count: 2)
    write = page.find("button[role='tab']", text: "Write")
    preview = page.find("button[role='tab']", text: "Preview")
    expect(write["aria-selected"]).to eq("true")
    expect(write["type"]).to eq("button")
    expect(write["aria-controls"]).to eq("issue_description_write")
    expect(write["data-action"]).to eq("click->markdown-preview#write")
    expect(preview["aria-selected"]).to eq("false")
    expect(preview["type"]).to eq("button")
    expect(preview["aria-controls"]).to eq("issue_description_preview")
    expect(preview["data-action"]).to eq("click->markdown-preview#preview")
    expect(write["id"]).to eq("issue_description_write_tab")
    expect(preview["id"]).to eq("issue_description_preview_tab")
    expect(page).to have_css(
      "#issue_description_write[aria-labelledby='issue_description_write_tab']"
    )
    expect(page).to have_css(
      "#issue_description_preview" \
        "[aria-labelledby='issue_description_preview_tab']",
      visible: :all
    )
  end

  it "wires the preview panel, status line and shortcut controllers" do
    issue = build(:issue, :detached)

    render_inline(described_class.new(issue:, labels: []))

    expect(page).to have_css(
      "form[data-controller='submit-shortcut']"
    )
    expect(page).to have_css(
      "div[data-controller='markdown-preview']" \
        "[data-markdown-preview-url-value='/description_preview']"
    )
    expect(page).to have_css(
      "#issue_description_write[role='tabpanel'] " \
        "textarea[data-markdown-preview-target='input']" \
        "[data-action='keydown->submit-shortcut#submit']"
    )
    expect(page).to have_css(
      "#issue_description_preview[role='tabpanel'][hidden]",
      visible: :all
    )
    expect(page).to have_css(
      "#issue_description_preview [aria-live='polite']" \
        "[data-markdown-preview-target='status']",
      visible: :all
    )
    expect(page).to have_css(
      "#issue_description_preview " \
        "[data-markdown-preview-target='output']:empty",
      visible: :all
    )
  end

  it "shows no project field" do
    issue = build(:issue, :detached)

    render_inline(described_class.new(issue:, labels: []))

    expect(page).to have_field("Title")
    expect(page).not_to have_field("Project")
    expect(page).not_to have_css("[name='issue[project_id]']", visible: :all)
  end

  it "submits an existing issue to its own address with PATCH" do
    issue = build_stubbed(:issue, :detached)

    render_inline(described_class.new(issue:, labels: []))

    expect(page).to have_css("form[action='#{issue_path(issue)}']")
    expect(page).to have_css(
      "input[name='_method'][value='patch']",
      visible: :all
    )
    expect(page).to have_button("Update Issue")
  end

  it "fills the title and description from the issue" do
    issue = build(
      :issue,
      :detached,
      title: "Broken thing",
      description: "**Bold** text\n\n- one"
    )
    component = described_class.new(issue:, labels: [])

    render_inline(component)

    expect(page).to have_field("Title", with: "Broken thing")
    expect(page).to have_field(
      "Description",
      with: "**Bold** text\n\n- one"
    )
  end

  it "shows validation errors" do
    issue = build(:issue, :detached, title: "")
    issue.validate
    component = described_class.new(issue:, labels: [])

    render_inline(component)

    expect(page).to have_content("can't be blank")
  end

  it "lists the six status labels in order with no blank option" do
    issue = build(:issue, :detached)

    render_inline(described_class.new(issue:, labels: []))

    options = page.all("select#issue_status option")
    expect(options.map(&:text)).to eq(
      ["Backlog", "Ready", "In Progress", "In Review", "Done", "Cancelled"]
    )
    expect(options.map { it[:value] }).to eq(
      %w[backlog ready in_progress in_review done cancelled]
    )
  end

  it "preselects Backlog for a new issue" do
    issue = build(:issue, :detached)

    render_inline(described_class.new(issue:, labels: []))

    expect(page).to have_select("Status", selected: "Backlog")
  end

  it "preselects the status of the issue" do
    issue = build(:issue, :detached, status: :in_review)

    render_inline(described_class.new(issue:, labels: []))

    expect(page).to have_select("Status", selected: "In Review")
  end

  it "preselects the saved status when the submitted status is unknown" do
    issue = build_stubbed(:issue, :detached, status: :ready)
    issue.status = "bogus"

    render_inline(described_class.new(issue:, labels: []))

    expect(page).to have_select("Status", selected: "Ready")
  end

  it "preselects the saved status when the submitted status is blank" do
    issue = build_stubbed(:issue, :detached, status: :ready)
    issue.status = ""

    render_inline(described_class.new(issue:, labels: []))

    expect(page).to have_select("Status", selected: "Ready")
  end

  it "keeps a valid status the user chose over the saved one" do
    issue = build_stubbed(:issue, :detached, status: :ready)
    issue.status = :done

    render_inline(described_class.new(issue:, labels: []))

    expect(page).to have_select("Status", selected: "Done")
  end

  it "renders a URL input for the pull request" do
    issue = build(:issue, :detached)

    render_inline(described_class.new(issue:, labels: []))

    expect(page).to have_field("Pull request URL", type: "url")
    expect(page).to have_css("input[name='issue[pr_url]']")
  end

  it "shows the stored pull request URL" do
    issue = build(:issue, :with_pr_url, :detached)

    render_inline(described_class.new(issue:, labels: []))

    expect(page).to have_field("Pull request URL", with: issue.pr_url)
  end

  it "renders one checkbox per label, checked for the issue's labels" do
    first = create(:issues_label, name: "Alpha")
    second = create(:issues_label, name: "<b>\"x\"&")
    issue = build(:issue, :detached, labels: [second])

    render_inline(
      described_class.new(issue:, labels: [first, second])
    )

    boxes = page.all("input[type='checkbox'][name='issue[label_ids][]']")
    expect(boxes.map { it[:value] }).to eq([first.id, second.id].map(&:to_s))
    expect(boxes.map { it.checked? }).to eq([false, true])
    expect(page).to have_unchecked_field("Alpha")
    expect(page).to have_checked_field("<b>\"x\"&")
    expect(page).not_to have_css("label b")
  end

  it "renders no label field without labels" do
    issue = build(:issue, :detached)

    render_inline(described_class.new(issue:, labels: []))

    expect(page).not_to have_css("[name='issue[label_ids][]']", visible: :all)
    expect(page).to have_field("Title")
  end
end

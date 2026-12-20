require "rails_helper"

RSpec.describe Issues::StatusMenuComponent, type: :component do
  def labels
    Issue.statuses.values
  end

  def trigger
    page.find("button[aria-label='Change status']")
  end

  def menu
    page.find("[popover][data-controller='status-menu']", visible: :all)
  end

  def rows
    menu.all("[data-status-menu-target=option]", visible: :all)
  end

  it "names the pill as the trigger of the menu" do
    issue = build_stubbed(:issue, status: :in_progress)

    render_inline(described_class.new(issue:))

    expect(trigger[:type]).to eq("button")
    expect(trigger[:id]).to eq(described_class.trigger_id(issue))
    expect(trigger[:popovertarget]).to eq(menu[:id])
    expect(menu[:id]).to eq(described_class.menu_id(issue))
    expect(trigger).to have_css("span.rounded-full", text: "In Progress")
    expect(trigger).to have_css("svg[data-status-icon='in_progress']")
    expect(trigger).not_to have_css("svg:not([data-status-icon])")
  end

  it "derives distinct ids from the Issue" do
    issue = build_stubbed(:issue)

    expect(described_class.trigger_id(issue)).to eq(
      "#{ActionView::RecordIdentifier.dom_id(issue)}_status_trigger"
    )
    expect(described_class.menu_id(issue)).to eq(
      "#{ActionView::RecordIdentifier.dom_id(issue)}_status_menu"
    )
  end

  it "lists the six statuses in order with icon, label and number" do
    issue = build_stubbed(:issue)

    render_inline(described_class.new(issue:))

    expect(rows.map { it["data-label"] }).to eq(labels)
    expect(rows.map { it.text(:all).squish }).to eq(
      labels.each_with_index.map { |label, index| "#{label}#{index + 1}" }
    )
    expect(rows.map { it.find("svg[data-status-icon]", visible: :all) }
      .map { it["data-status-icon"] }).to eq(Issue.statuses.keys)
    expect(rows.map { it.find("kbd", visible: :all).text(:all) })
      .to eq(%w[1 2 3 4 5 6])
  end

  it "sends a pick of another status as a PATCH with its key" do
    issue = build_stubbed(:issue, status: :ready)

    render_inline(described_class.new(issue:))

    forms = menu.all("form", visible: :all)
    expect(forms.size).to eq(5)
    expect(forms.map { it[:action] }.uniq).to eq([issue_status_path(issue)])
    expect(forms.map { it.find("input[name=_method]", visible: :all).value })
      .to eq(["patch"] * 5)
    keys = forms.map { it.find("input[name=status]", visible: :all).value }
    expect(keys).to eq(Issue.statuses.keys - ["ready"])
    expect(forms.flat_map { it.all("button", visible: :all) }.size).to eq(5)
  end

  it "closes the menu from the current row without a request" do
    issue = build_stubbed(:issue, status: :done)

    render_inline(described_class.new(issue:))

    current = menu.find("[aria-current='true']", visible: :all)
    expect(current.tag_name).to eq("button")
    expect(current[:type]).to eq("button")
    expect(current[:popovertarget]).to eq(menu[:id])
    expect(current[:popovertargetaction]).to eq("hide")
    expect(current["data-label"]).to eq("Done")
    expect(current).to have_css("svg[data-role=current-status]", visible: :all)
    expect(menu.all("form [aria-current]", visible: :all)).to be_empty
  end

  it "marks only the current row" do
    issue = build_stubbed(:issue, status: :in_review)

    render_inline(described_class.new(issue:))

    expect(menu.all("[aria-current]", visible: :all).size).to eq(1)
    checks = menu.all("svg[data-role=current-status]", visible: :all)
    expect(checks.size).to eq(1)
    expect(checks.first["aria-hidden"]).to eq("true")
    expect(menu.all("form", visible: :all).size).to eq(5)
  end

  it "renders a text filter that takes the focus on open" do
    issue = build_stubbed(:issue)

    render_inline(described_class.new(issue:))

    field = menu.find("input[type=text]", visible: :all)
    expect(field[:type]).to eq("text")
    expect(field[:autofocus]).not_to be_nil
    expect(field[:autocomplete]).to eq("off")
    expect(field[:placeholder]).to eq("Change status…")
    expect(field["aria-label"]).to eq("Filter statuses")
    expect(field["data-status-menu-target"]).to eq("filter")
    expect(field["data-action"]).to eq("input->status-menu#filter")
  end

  it "wires the menu to the status-menu controller" do
    issue = build_stubbed(:issue)

    render_inline(described_class.new(issue:))

    expect(menu["data-action"].split).to eq(
      %w[
        beforetoggle->status-menu#reset keydown->status-menu#navigate
        submit->status-menu#close
      ]
    )
    expect(menu["data-ctrl-navigation"]).to eq("")
    expect(menu[:class].split).to include(
      "w-60", "max-w-[calc(100vw-2rem)]",
      "[position-area:bottom_span-right]",
      "[position-try-fallbacks:flip-inline]"
    )
  end
end

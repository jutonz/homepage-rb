require "rails_helper"

RSpec.describe Issues::ParentSearchResultsComponent, type: :component do
  def render_with(issues:, query: "q")
    issue = build_stubbed(:issue)
    render_inline(described_class.new(issue:, issues:, query:))
    issue
  end

  it "renders a Set as parent button for each issue that patches the route" do
    first = build_stubbed(:issue, title: "<b>Disk</b> full", number: 3)
    second = build_stubbed(:issue, title: "Cert expired", number: 4)
    current = render_with(issues: [first, second])

    forms = page.all("form")
    buttons = page.all("button").map { it.text.squish }
    expect(page).to have_css("turbo-frame##{described_class::FRAME_ID}")
    expect(buttons).to eq([
      "#{first.identifier} <b>Disk</b> full Set as parent",
      "#{second.identifier} Cert expired Set as parent"
    ])
    expect(forms.map { it[:action] }).to eq(
      [issue_parent_path(current)] * 2
    )
    expect(page.all("input[name='_method']", visible: :all).map {
      it[:value]
    }).to eq(%w[patch patch])
    expect(page.all("input[name='parent_id']", visible: :all).map {
      it[:value]
    }).to eq([first.id.to_s, second.id.to_s])
    expect(page).not_to have_css("button b")
    expect(page).not_to have_content("No Issues match")
  end

  it "marks each row as a palette result that can show as active" do
    first = build_stubbed(:issue, number: 3)
    second = build_stubbed(:issue, number: 4)
    render_with(issues: [first, second])

    buttons = page.all("button")
    expect(buttons.map { it["data-role"] }).to eq(
      %w[palette-result palette-result]
    )
    expect(buttons.map { it[:class].split }).to all(
      include("data-active:bg-sky-100")
    )
  end

  it "shows the empty message when a query matches nothing" do
    render_with(issues: [], query: "zzz")

    expect(page).to have_css("p", text: 'No Issues match "zzz"')
    expect(page).not_to have_css("button")
  end

  it "shows no message for an empty query" do
    render_with(issues: [], query: "")

    expect(page).not_to have_content("No Issues match")
  end
end

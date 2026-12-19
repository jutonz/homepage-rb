require "rails_helper"

RSpec.describe Issues::LinksComponent, type: :component do
  def render_with(results)
    issue = build_stubbed(:issue)
    allow(Issues::LinksQuery).to receive(:call).with(issue:)
      .and_return(results)
    render_inline(described_class.new(issue:))
    issue
  end

  it "renders a links section with a heading" do
    render_with([])

    expect(page).to have_css("section#issue_links h2", text: "Links")
  end

  it "shows only the groups that have rows, in a fixed order" do
    render_with([
      build_stubbed(
        :issues_link_result,
        :related,
        other_issue: build_stubbed(:issue, title: "R", number: 1)
      ),
      build_stubbed(
        :issues_link_result,
        other_issue: build_stubbed(:issue, title: "B", number: 2)
      ),
      build_stubbed(
        :issues_link_result,
        :blocked_by,
        other_issue: build_stubbed(:issue, title: "BB", number: 3)
      )
    ])

    headings = page.all("h3").map { it.text.squish }
    expect(headings).to eq(["Blocks", "Blocked by", "Related"])
    expect(page.all("ul").size).to eq(3)
  end

  it "shows the Duplicate groups after Related" do
    render_with([
      build_stubbed(
        :issues_link_result,
        :duplicated_by,
        other_issue: build_stubbed(:issue, title: "O", number: 1)
      ),
      build_stubbed(
        :issues_link_result,
        :duplicate_of,
        other_issue: build_stubbed(:issue, title: "U", number: 2)
      ),
      build_stubbed(
        :issues_link_result,
        :related,
        other_issue: build_stubbed(:issue, title: "R", number: 3)
      )
    ])

    headings = page.all("h3").map { it.text.squish }
    expect(headings).to eq(["Related", "Duplicate of", "Duplicated by"])
  end

  it "omits a group with no rows" do
    render_with([
      build_stubbed(
        :issues_link_result,
        :related,
        other_issue: build_stubbed(:issue, title: "R", number: 1)
      )
    ])

    headings = page.all("h3").map { it.text.squish }
    expect(headings).to eq(["Related"])
    expect(page).to have_css("li", count: 1)
  end

  it "shows the heading and the form but no group without links" do
    render_with([])

    expect(page).not_to have_css("h3")
    expect(page).not_to have_css("li")
    expect(page).to have_css("form")
  end

  it "keeps the given order of rows inside a group" do
    render_with([
      build_stubbed(
        :issues_link_result,
        other_issue: build_stubbed(:issue, title: "First", number: 1)
      ),
      build_stubbed(
        :issues_link_result,
        other_issue: build_stubbed(:issue, title: "Second", number: 2)
      )
    ])

    rows = page.all("li").map { it.text.squish }
    expect(rows.map { it.split.first(2).last }).to eq(%w[First Second])
  end

  it "renders a search form that targets the results frame" do
    issue = render_with([])

    form = page.find("form")
    expect(form[:action]).to eq(issue_link_search_path(issue))
    expect(form[:method]).to eq("get")
    expect(form[:"data-turbo-frame"]).to eq("issue_link_search_results")
    expect(form[:"data-controller"]).to eq("auto-submit-form")
  end

  it "renders a type select that resubmits on change" do
    render_with([])

    select = page.find("form select")
    options = select.all("option").map { [it.text, it[:value]] }
    expect(select[:name]).to eq("type")
    expect(select[:"aria-label"]).to eq("Link type")
    expect(select[:"data-action"]).to eq("change->auto-submit-form#submit")
    expect(options).to eq([
      %w[Blocks blocks], ["Blocked by", "blocked_by"], %w[Related related],
      ["Duplicate of", "duplicate_of"], ["Duplicated by", "duplicated_by"]
    ])
  end

  it "renders a search field that submits as the user types" do
    render_with([])

    field = page.find("form input[name='query']")
    expect(field[:autocomplete]).to eq("off")
    expect(field[:"aria-label"]).to eq("Find an Issue to link")
    expect(field[:"data-action"]).to eq("input->auto-submit-form#submit")
    expect(field[:"data-auto-submit-form-target"]).to eq("query")
    expect(field[:value].to_s).to eq("")
  end

  it "renders an empty results frame" do
    render_with([])

    expect(page).to have_css(
      "turbo-frame#issue_link_search_results[target='_top']"
    )
    expect(page).not_to have_css("turbo-frame#issue_link_search_results *")
  end

  it "renders the rows element before the form, apart from the form" do
    issue = render_with([])

    expect(page).to have_css(
      "section#issue_links > div#link_rows_issue_#{issue.id} + form"
    )
    expect(page).not_to have_css("#link_rows_issue_#{issue.id} form")
    expect(page).not_to have_css("#link_rows_issue_#{issue.id} turbo-frame")
  end
end

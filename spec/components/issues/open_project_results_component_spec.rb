require "rails_helper"

RSpec.describe Issues::OpenProjectResultsComponent, type: :component do
  it "renders a muted key and name link for each Project in a frame" do
    first = build_stubbed(:issues_project, key: "WEB", name: "Homepage")
    second = build_stubbed(:issues_project, key: "OPS", name: "Infra")

    render_inline(described_class.new(projects: [first, second], query: ""))

    links = page.all("a")
    expect(page).to have_css(
      "turbo-frame##{described_class::FRAME_ID}[target='_top']"
    )
    expect(links.map { it.text.squish }).to eq(["WEB Homepage", "OPS Infra"])
    expect(links.map { it[:href] }).to eq(
      [project_path(first), project_path(second)]
    )
    expect(links.map { it["data-role"] }).to eq(%w[palette-result] * 2)
    expect(page).to have_css("a span.text-fg-muted", text: "WEB")
    expect(page).not_to have_content("No projects yet")
    expect(page).not_to have_content("No matching projects")
  end

  it "shows No projects yet and a plain New Project link when blank" do
    results = [nil, "", "   "].map do |query|
      render_inline(described_class.new(projects: [], query:))
      link = page.find("a")
      [
        page.has_content?("No projects yet"),
        link.text, link[:href], link["data-role"]
      ]
    end

    expect(results).to eq(
      [[true, "New Project", new_project_path, nil]] * 3
    )
  end

  it "shows No matching projects and no link when text matches nothing" do
    render_inline(described_class.new(projects: [], query: "zzz"))

    expect(page).to have_css("p", text: "No matching projects")
    expect(page).not_to have_css("a")
    expect(page).not_to have_content("No projects yet")
  end

  it "shows HTML characters in the key and name as text" do
    project = build_stubbed(:issues_project, key: "<b>&", name: "<i>&</i>")

    render_inline(described_class.new(projects: [project], query: ""))

    expect(page.find("a").text.squish).to eq("<b>& <i>&</i>")
    expect(page).not_to have_css("b")
    expect(page).not_to have_css("i")
  end
end

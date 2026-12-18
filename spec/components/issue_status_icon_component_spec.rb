require "rails_helper"

RSpec.describe IssueStatusIconComponent, type: :component do
  def svg
    page.find("svg[data-status-icon]")
  end

  def shapes
    svg.all("circle, path").map do |node|
      node.native.attribute_nodes.to_h { [it.name, it.value] }
        .merge("tag" => node.tag_name)
    end
  end

  it "draws an icon as a hidden 16 px outline" do
    render_inline(described_class.new(status: "backlog"))

    expect(svg["data-status-icon"]).to eq("backlog")
    expect(svg.native.attribute_nodes.to_h { [it.name, it.value] })
      .to include("viewbox" => "0 0 16 16", "fill" => "none")
    expect(svg["stroke-width"]).to eq("1.5")
    expect(svg["aria-hidden"]).to eq("true")
    expect(svg[:class].split).to include("size-4", "shrink-0")
  end

  it "draws backlog as a dashed circle" do
    render_inline(described_class.new(status: "backlog"))

    expect(svg[:class].split).to include("text-fg-subtle")
    expect(shapes).to eq([
      {"tag" => "circle", "cx" => "8", "cy" => "8", "r" => "6",
       "stroke-dasharray" => "2 2"}
    ])
  end

  it "draws ready as a plain circle" do
    render_inline(described_class.new(status: "ready"))

    expect(svg[:class].split).to include("text-blue-500")
    expect(shapes).to eq([
      {"tag" => "circle", "cx" => "8", "cy" => "8", "r" => "6"}
    ])
  end

  it "draws in progress as a ring with the right half filled" do
    render_inline(described_class.new(status: "in_progress"))

    expect(svg[:class].split).to include("text-purple-500")
    expect(shapes).to eq([
      {"tag" => "circle", "cx" => "8", "cy" => "8", "r" => "6"},
      {"tag" => "path", "d" => "M8 4a4 4 0 0 1 0 8Z", "fill" => "currentColor"}
    ])
  end

  it "draws in review as a ring with three quarters filled" do
    render_inline(described_class.new(status: "in_review"))

    expect(svg[:class].split).to include("text-teal-500")
    expect(shapes).to eq([
      {"tag" => "circle", "cx" => "8", "cy" => "8", "r" => "6"},
      {"tag" => "path", "d" => "M8 4a4 4 0 1 1-4 4h4Z",
       "fill" => "currentColor"}
    ])
  end

  it "draws done as a filled disc with a white check" do
    render_inline(described_class.new(status: "done"))

    expect(svg[:class].split).to include("text-green-600")
    expect(shapes).to eq([
      {"tag" => "circle", "cx" => "8", "cy" => "8", "r" => "7",
       "fill" => "currentColor"},
      {"tag" => "path", "d" => "m5 8 2 2 4-4", "stroke" => "white"}
    ])
  end

  it "draws cancelled as a filled disc with a white cross" do
    render_inline(described_class.new(status: "cancelled"))

    expect(svg[:class].split).to include("text-red-500")
    expect(shapes).to eq([
      {"tag" => "circle", "cx" => "8", "cy" => "8", "r" => "7",
       "fill" => "currentColor"},
      {"tag" => "path", "d" => "m5.5 5.5 5 5m0-5-5 5", "stroke" => "white"}
    ])
  end

  it "raises for a status it does not know" do
    expect {
      render_inline(described_class.new(status: "nope"))
    }.to raise_error(KeyError)
  end
end

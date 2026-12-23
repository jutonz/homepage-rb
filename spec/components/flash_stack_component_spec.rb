require "rails_helper"

RSpec.describe FlashStackComponent, type: :component do
  def stack = page.find("[data-role=flash-stack]", visible: :all)

  def flash_types(region)
    stack.all("[role=#{region}] [data-role=flash]", visible: :all)
      .map { it["data-flash-type"] }
  end

  it "renders a status region above an empty alert region" do
    render_inline(described_class.new(flashes: {}))

    regions = stack.all("[role]", visible: :all)
    expect(regions.map { it["role"] }).to eq(%w[status alert])
    expect(regions.map { it["data-flash-stack-target"] }).to eq(
      %w[status alert]
    )
    expect(regions.map { it.all("*", visible: :all).size }).to eq([0, 0])
  end

  it "gives the alert region an id for a stream to target" do
    render_inline(described_class.new(flashes: {}))

    alert = stack.find("[role=alert]", visible: :all)
    expect(alert[:id]).to eq(described_class::ALERT_ID)
  end

  it "wires the Flash stack controller to the event and the morph" do
    render_inline(described_class.new(flashes: {}))

    expect(stack["data-controller"]).to eq("flash-stack")
    expect(stack["data-action"].split).to eq(
      [
        "flash:show@window->flash-stack#show",
        "turbo:before-morph-element->flash-stack#keep"
      ]
    )
  end

  it "keeps the stack fixed with the Flash position classes" do
    render_inline(described_class.new(flashes: {}))

    expect(stack[:class].split).to include(
      "fixed", "bottom-20", "left-4", "right-4", "md:left-10", "md:right-10"
    )
    expect(stack[:class].split).not_to include("gap-y-3")
  end

  it "gaps the alert region only when it holds a Flash" do
    render_inline(described_class.new(flashes: {}))

    status = stack.find("[role=status]", visible: :all)
    alert = stack.find("[role=alert]", visible: :all)
    expect(status[:class].split).to include("flex", "flex-col", "gap-y-3")
    expect(alert[:class].split).to include(
      "flex", "flex-col", "gap-y-3", "has-[>*]:mt-3"
    )
  end

  it "holds one template for each type, notice first" do
    render_inline(described_class.new(flashes: {}))

    templates = Nokogiri::HTML5.fragment(rendered_content)
      .css("[data-role=flash-stack] > template")
    fragments = templates.map { it.at_css("[data-role=flash]") }
    expect(templates.map { it["data-flash-stack-target"] }.uniq).to eq(
      ["template"]
    )
    expect(fragments.map { it["data-flash-type"] }).to eq(
      %w[notice success warning alert error]
    )
    expect(fragments.map { it.text }).to eq([""] * 5)
    expect(fragments.map { it["data-controller"] }.uniq).to eq(["flash"])
    expect(fragments.map { it["data-flash-delay-value"] }.uniq).to eq(
      [FlashComponent::DISMISS_DELAY_MS.to_s]
    )
  end

  it "puts notice, success and warning in the status region" do
    flashes = {
      "notice" => "N", "success" => "S", "warning" => "W"
    }

    render_inline(described_class.new(flashes:))

    expect(flash_types("status")).to eq(%w[notice success warning])
    expect(flash_types("alert")).to eq([])
    flash = stack.find("[role=status] [data-flash-type=notice]")
    expect(flash["data-role"]).to eq("flash")
    expect(flash["data-controller"]).to eq("flash")
    expect(flash["data-flash-delay-value"]).to eq("5000")
    expect(flash["data-flash-origin"]).to be_nil
  end

  it "puts alert and error in the alert region" do
    render_inline(
      described_class.new(flashes: {"alert" => "A", "error" => "E"})
    )

    expect(flash_types("alert")).to eq(%w[alert error])
    expect(flash_types("status")).to eq([])
  end

  it "puts an unknown type in the status region with the notice look" do
    render_inline(described_class.new(flashes: {"info" => "Hm"}))

    expect(flash_types("status")).to eq(["info"])
    expect(page).to have_css(
      "[role=status] .border-sky-500.bg-sky-50.dark\\:bg-sky-950",
      text: "Hm", visible: :all
    )
  end

  it "stacks a notice in the status region above an alert" do
    flashes = {"alert" => "Bad", "notice" => "Good"}

    render_inline(described_class.new(flashes:))

    regions = stack.all("[role]", visible: :all)
    expect(regions.map { it["role"] }).to eq(%w[status alert])
    expect(regions.first).to have_css("[data-flash-type=notice]", text: "Good")
    expect(regions.last).to have_css("[data-flash-type=alert]", text: "Bad")
    expect(flash_types("status")).to eq(["notice"])
    expect(flash_types("alert")).to eq(["alert"])
  end
end

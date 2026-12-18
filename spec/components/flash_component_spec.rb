require "rails_helper"

RSpec.describe FlashComponent, type: :component do
  it "renders a message and type" do
    component = described_class.new(message: "hi", type: "notice")
    render_inline(component)

    expect(page).to have_css(
      "[data-role=flash][data-flash-type=notice]",
      text: "hi"
    )
  end

  it "applies sky border and bg for notice type" do
    component = described_class.new(message: "Info", type: "notice")
    render_inline(component)

    expect(page).to have_css(
      ".border-sky-500.bg-sky-50.dark\\:bg-sky-950",
      text: "Info"
    )
  end

  it "applies emerald border and bg for success type" do
    component = described_class.new(message: "Success!", type: "success")
    render_inline(component)

    expect(page).to have_css(
      ".border-emerald-500.bg-emerald-50.dark\\:bg-emerald-950",
      text: "Success!"
    )
  end

  it "applies rose border and bg for error type" do
    component = described_class.new(message: "Error!", type: "error")
    render_inline(component)

    expect(page).to have_css(
      ".border-rose-500.bg-rose-50.dark\\:bg-rose-950",
      text: "Error!"
    )
  end

  it "applies rose border and bg for alert type" do
    component = described_class.new(message: "Alert!", type: "alert")
    render_inline(component)

    expect(page).to have_css(
      ".border-rose-500.bg-rose-50.dark\\:bg-rose-950",
      text: "Alert!"
    )
  end

  it "applies amber border and bg for warning type" do
    component = described_class.new(message: "Warning!", type: "warning")
    render_inline(component)

    expect(page).to have_css(
      ".border-amber-500.bg-amber-50.dark\\:bg-amber-950",
      text: "Warning!"
    )
  end

  it "falls back to sky for an unknown type" do
    component = described_class.new(message: "Hm", type: "mystery")
    render_inline(component)

    expect(page).to have_css(
      ".border-sky-500.bg-sky-50.dark\\:bg-sky-950",
      text: "Hm"
    )
  end

  it "keeps a literal class string in the source for each kind" do
    source = Rails.root.join("app/components/flash_component.rb").read

    %w[sky emerald rose amber].each do |color|
      expect(source).to include(
        "border-#{color}-500 bg-#{color}-50 dark:bg-#{color}-950"
      )
    end
    expect(source).not_to match(/border-#\{/)
    expect(source).not_to match(/bg-#\{/)
  end

  it "attaches the flash controller" do
    component = described_class.new(message: "hi", type: "notice")
    render_inline(component)

    expect(page).to have_css(
      "[data-role=flash][data-controller=flash]",
      text: "hi"
    )
  end

  it "passes the dismiss delay to the controller" do
    component = described_class.new(message: "hi", type: "notice")
    render_inline(component)

    expect(page).to have_css("[data-flash-delay-value='5000']")
  end

  it "attaches the flash controller to an alert" do
    component = described_class.new(message: "Alert!", type: "alert")
    render_inline(component)

    expect(page).to have_css(
      "[data-role=flash][data-controller=flash]",
      text: "Alert!"
    )
  end
end

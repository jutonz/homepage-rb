require "rails_helper"

RSpec.describe CopyButtonComponent, type: :component do
  def render_button(value: "jutonz/INFRA-3", label: "Copy branch name")
    render_inline(described_class.new(value:, label:))
  end

  it "wires a wrapper to the copy controller with an escaped value" do
    render_button(value: "a&b")

    expect(page).to have_css(
      "span.inline-flex[data-controller=copy]" \
      "[data-copy-value-value='a&b'][data-copy-delay-value='2000']" \
      "[data-copy-label-value='Copy branch name']"
    )
    expect(rendered_content).to include('data-copy-value-value="a&amp;b"')
  end

  it "renders an unstyled icon-only button named by its label" do
    render_button(label: "Copy thing")

    button = page.find("button[type=button]")
    expect(button["aria-label"]).to eq("Copy thing")
    expect(button["title"]).to eq("Copy thing")
    expect(button["data-action"]).to eq("copy#copy")
    expect(button["data-copy-target"]).to eq("button")
    expect(button.text.strip).to eq("")
    expect(button[:class].split).to contain_exactly(
      "cursor-pointer", "rounded", "p-1", "text-fg-muted",
      "hover:text-fg-secondary"
    )
  end

  it "shows a clipboard icon and hides the success and failure icons" do
    render_button

    idle = "button svg[data-copy-target=idleIcon].size-4[aria-hidden=true]"
    success = "button svg[data-copy-target=successIcon].text-green-600" \
      "[hidden][aria-hidden=true]"
    failure = "button svg[data-copy-target=failureIcon].text-red-600" \
      "[hidden][aria-hidden=true]"
    expect(page).to have_css(idle)
    expect(page).not_to have_css("#{idle}[hidden]")
    expect(page).to have_css(success, visible: :all)
    expect(page).to have_css(failure, visible: :all)
  end

  it "keeps an empty polite live region outside the button" do
    render_button

    expect(page).to have_css(
      "[data-controller=copy] > span.sr-only[aria-live=polite]" \
      "[data-copy-target=status]",
      visible: :all
    )
    status = page.find("[data-copy-target=status]", visible: :all)
    expect(status.text(:all)).to eq("")
    expect(page).not_to have_css("button [aria-live]", visible: :all)
  end
end

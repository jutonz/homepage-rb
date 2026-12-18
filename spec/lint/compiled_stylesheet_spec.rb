require "rails_helper"

RSpec.describe "Compiled stylesheet", type: :component do
  def compiled_css
    Rails.root.join("app/assets/builds/tailwind.css").read
  end

  def selector_pattern(class_name)
    escaped = Regexp.escape(".#{class_name.gsub(":", "\\:")}")
    /#{escaped}(?![\w-])/
  end

  def flash_classes
    %w[notice success error alert warning].flat_map do |type|
      render_inline(FlashComponent.new(message: "m", type:))
      page.find("[data-role=flash]")[:class].split
    end
  end

  it "holds every border, background and dark class of each flash kind" do
    css = compiled_css
    classes = flash_classes.uniq.grep(/\A(?:dark:)?(?:border|bg)-/)

    missing = classes.reject { css.match?(selector_pattern(it)) }

    expected = %w[sky emerald rose amber].flat_map do |colour|
      ["border-#{colour}-500", "bg-#{colour}-50", "dark:bg-#{colour}-950"]
    end
    expect(classes).to include(*expected)
    expect(missing).to eq([])
  end

  it "matches a whole selector, not the start of a longer one" do
    css = ".bg-sky-500{color:red}"

    expect(css).to match(selector_pattern("bg-sky-500"))
    expect(css).not_to match(selector_pattern("bg-sky-50"))
  end
end

require "rails_helper"

RSpec.describe MarkdownComponent, type: :component do
  def render_markdown(markdown)
    render_inline(described_class.new(markdown:))
  end

  it "renders headings, emphasis, lists, links and code in a prose box" do
    markdown = <<~MD
      # Title

      Some *em* and **strong** text, [a link](https://example.com).

      - one
      - two

      ```
      puts 1
      ```
    MD

    render_markdown(markdown)

    expect(page).to have_css(
      "div.prose.prose-gray.max-w-none h1",
      text: "Title"
    )
    expect(page).to have_css("em", text: "em")
    expect(page).to have_css("strong", text: "strong")
    expect(page).to have_link("a link", href: "https://example.com")
    expect(page).to have_css("ul li", text: "two")
    expect(page).to have_css("pre code", text: "puts 1")
  end

  it "renders tables, task lists, strikethrough and bare URLs" do
    markdown = <<~MD
      | a | b |
      |:--|--:|
      | 1 | 2 |

      - [ ] todo
      - [x] done

      ~~gone~~ https://example.com/x
    MD

    render_markdown(markdown)

    expect(page).to have_css("table thead tr th[align='left']", text: "a")
    expect(page).to have_css("table tbody td[align='right']", text: "2")
    expect(page).to have_css("input[type='checkbox'][disabled]", count: 2)
    expect(page).to have_css("input[type='checkbox'][checked]", count: 1)
    expect(page).to have_css("del", text: "gone")
    expect(page).to have_link(
      "https://example.com/x",
      href: "https://example.com/x"
    )
  end

  it "adds no heading anchors and no code colors" do
    render_markdown("# Head\n\n```ruby\nputs 1\n```\n")

    expect(page).to have_css("h1", text: "Head")
    expect(page).not_to have_css("h1 a")
    expect(page).not_to have_css("[style]")
  end

  it "drops raw HTML and keeps the text around it" do
    markdown = "<script>alert(1)</script>\n\n" \
      "<b onclick=\"x()\">bold</b> <img src=x onerror=\"y()\">"

    render_markdown(markdown)

    expect(page).to have_content("bold")
    expect(page).not_to have_css("script")
    expect(page).not_to have_css("b")
    expect(page).not_to have_css("img")
    expect(page).not_to have_css("[onclick], [onerror]")
    expect(rendered_content).not_to include("alert(1)")
  end

  it "strips javascript: and data: targets in any spelling" do
    markdown = [
      "[a](javascript:alert(1))",
      "[b](JAVASCRIPT:alert(1))",
      "[c](&#106;avascript:alert(1))",
      "[d]( javascript:alert(1))",
      "<javascript:alert(1)>",
      "[e](data:text/html;base64,PHNjcmlwdD4=)"
    ].join("\n\n")

    render_markdown(markdown)

    expect(page).to have_css("a", minimum: 4)
    hrefs = page.all("a").map { it[:href].to_s }
    expect(hrefs).to all(satisfy { !it.match?(/javascript|data:/i) })
  end

  it "shows <, > and & as text" do
    render_markdown("a < b > c & d")

    expect(page).to have_css("p", exact_text: "a < b > c & d")
    expect(rendered_content).to include("a &lt; b &gt; c &amp; d")
  end

  it "renders nothing for a blank description" do
    render_markdown("")

    expect(rendered_content).to eq("")
  end

  it "renders nothing for a whitespace-only description" do
    render_markdown("   \n\t\n")

    expect(rendered_content).to eq("")
  end
end

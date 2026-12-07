# typed: true

class MarkdownComponent < ApplicationComponent
  OPTIONS = {
    render: {unsafe: false},
    extension: {
      table: true,
      tasklist: true,
      strikethrough: true,
      autolink: true,
      tagfilter: true,
      header_ids: nil
    }
  }.freeze
  PLUGINS = {syntax_highlighter: nil}.freeze
  SANITIZER = Rails::HTML5::SafeListSanitizer
  ALLOWED_TAGS =
    (SANITIZER.allowed_tags.to_a + %w[table thead tbody tr th td input])
      .freeze
  ALLOWED_ATTRIBUTES =
    (SANITIZER.allowed_attributes.to_a + %w[type checked disabled align])
      .freeze

  erb_template <<~ERB
    <div class="prose prose-gray max-w-none">
      <%= sanitize(html, tags: ALLOWED_TAGS, attributes: ALLOWED_ATTRIBUTES) %>
    </div>
  ERB

  sig { params(markdown: String).void }
  def initialize(markdown:)
    @markdown = markdown
  end

  sig { returns(T::Boolean) }
  def render?
    @markdown.present?
  end

  private

  sig { returns(String) }
  def html
    Commonmarker.to_html(@markdown, options: OPTIONS, plugins: PLUGINS)
  end
end

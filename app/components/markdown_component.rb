# typed: strict

class MarkdownComponent < ApplicationComponent
  OPTIONS = T.let(
    {
      render: {unsafe: false},
      extension: {
        table: true,
        tasklist: true,
        strikethrough: true,
        autolink: true,
        tagfilter: true
      }
    }.freeze,
    T::Hash[Symbol, T::Hash[Symbol, T::Boolean]]
  )
  SANITIZER = T.let(
    Rails::HTML5::SafeListSanitizer,
    T.class_of(Rails::HTML5::SafeListSanitizer)
  )
  ALLOWED_TAGS = T.let(
    (SANITIZER.allowed_tags.to_a + %w[table thead tbody tr th td input])
      .freeze,
    T::Array[String]
  )
  ALLOWED_ATTRIBUTES = T.let(
    (SANITIZER.allowed_attributes.to_a + %w[type checked disabled align])
      .freeze,
    T::Array[String]
  )

  erb_template <<~ERB
    <div class="prose prose-gray dark:prose-invert max-w-none">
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
    Commonmarker.to_html(@markdown, options: OPTIONS)
  end
end

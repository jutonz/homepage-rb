# typed: strict

class IssueStatusIconComponent < ApplicationComponent
  COLORS = T.let(
    {
      "backlog" => "text-fg-subtle",
      "ready" => "text-blue-500",
      "in_progress" => "text-purple-500",
      "in_review" => "text-teal-500",
      "done" => "text-green-600 dark:text-green-400",
      "cancelled" => "text-red-500"
    }.freeze,
    T::Hash[String, String]
  )

  erb_template <<~ERB
    <svg
      viewBox="0 0 16 16"
      fill="none"
      stroke="currentColor"
      stroke-width="1.5"
      aria-hidden="true"
      data-status-icon="<%= @status %>"
      class="size-4 shrink-0 <%= COLORS.fetch(@status) %>"
    ><%= shape %></svg>
  ERB

  sig { params(status: String).void }
  def initialize(status:)
    @status = status
  end

  private

  sig { returns(T.nilable(ActiveSupport::SafeBuffer)) }
  def shape
    case @status
    when "backlog"
      tag.circle(cx: 8, cy: 8, r: 6, "stroke-dasharray": "2 2")
    when "ready"
      tag.circle(cx: 8, cy: 8, r: 6)
    when "in_progress"
      ring_with("M8 4a4 4 0 0 1 0 8Z")
    when "in_review"
      ring_with("M8 4a4 4 0 1 1-4 4h4Z")
    when "done"
      disc_with("m5 8 2 2 4-4")
    when "cancelled"
      disc_with("m5.5 5.5 5 5m0-5-5 5")
    end
  end

  sig { params(path: String).returns(ActiveSupport::SafeBuffer) }
  def ring_with(path)
    safe_join([
      tag.circle(cx: 8, cy: 8, r: 6),
      tag.path(d: path, fill: "currentColor")
    ])
  end

  sig { params(path: String).returns(ActiveSupport::SafeBuffer) }
  def disc_with(path)
    safe_join([
      tag.circle(cx: 8, cy: 8, r: 7, fill: "currentColor"),
      tag.path(d: path, stroke: "white")
    ])
  end
end

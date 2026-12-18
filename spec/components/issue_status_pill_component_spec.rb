require "rails_helper"

RSpec.describe IssueStatusPillComponent, type: :component do
  {
    "backlog" => ["gray", "Backlog"],
    "ready" => ["blue", "Ready"],
    "in_progress" => ["purple", "In Progress"],
    "in_review" => ["teal", "In Review"],
    "done" => ["green", "Done"],
    "cancelled" => ["red", "Cancelled"]
  }.each do |status, (color, label)|
    it "renders a #{color} pill labelled #{label} for #{status}" do
      issue = build_stubbed(:issue, status:)

      render_inline(described_class.new(issue:))

      pill_classes =
        if color == "gray"
          "span.bg-surface-strong.text-fg-soft"
        else
          "span.bg-#{color}-100.text-#{color}-800"
        end
      expect(page).to have_css(
        pill_classes,
        text: label,
        exact_text: true,
        normalize_ws: true
      )
      expect(page).to have_css(
        "span.rounded-full svg[data-status-icon='#{status}']"
      )
    end
  end
end

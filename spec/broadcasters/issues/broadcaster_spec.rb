require "rails_helper"

RSpec.describe Issues::Broadcaster do
  def stream_for(issue) = live_updates(issue.user).sole

  def card_id(issue) = Issues::IssueCardComponent.target_id(issue)

  def order(*issues)
    issues.each_with_index do |issue, i|
      issue.update_columns(position: 100 + i * 10)
    end
  end

  def paths = Rails.application.routes.url_helpers

  describe ".issue_changed" do
    it "places the Card in its column after the neighbor Card" do
      user = create(:user)
      project = create(:issues_project, user:)
      below = create(:issue, user:, project:, status: :ready)
      moved = create(:issue, user:, project:, status: :ready)
      above = create(:issue, user:, project:, status: :ready)
      order(below, moved, above)

      described_class.issue_changed(moved)

      stream = stream_for(moved)
      expect(stream["action"]).to eq("place_card")
      expect(stream["target"])
        .to eq(Issues::BoardComponent.column_id(project, "ready"))
      expect(stream["board"]).to eq(Issues::BoardComponent.target_id(project))
      expect(stream.raw).to start_with("<turbo-stream")
      expect(stream.raw).not_to include("<html")
      expect(stream["previous-card"]).to eq(card_id(below))
      expect(stream["previous-card"]).not_to eq(card_id(above))
      expect(stream.card).to have_css(
        "a##{card_id(moved)}[href='#{paths.issue_path(moved)}']" \
          "[data-position-url='#{paths.issue_position_path(moved)}']"
      )
    end

    it "leaves out the neighbor when no Card comes before the Card" do
      user = create(:user)
      project = create(:issues_project, user:)
      moved = create(:issue, user:, project:, status: :done)
      later = create(:issue, user:, project:, status: :done)
      order(moved, later)

      described_class.issue_changed(moved)

      stream = stream_for(moved)
      expect(stream["action"]).to eq("place_card")
      expect(stream["previous-card"]).to be_nil
      expect(stream.card).to have_css("##{card_id(moved)}")
    end

    it "names the neighbor among the Issues of the same Project and status" do
      user = create(:user)
      project = create(:issues_project, user:)
      other_project = create(:issues_project, user:)
      elsewhere = create(:issue, user:, project: other_project, status: :ready)
      backlog = create(:issue, user:, project:, status: :backlog)
      far = create(:issue, user:, project:, status: :ready)
      neighbor = create(:issue, user:, project:, status: :ready)
      moved = create(:issue, user:, project:, status: :ready)
      order(far, neighbor, moved)
      elsewhere.update_columns(position: 115)
      backlog.update_columns(position: 115)

      described_class.issue_changed(moved)

      expect(stream_for(moved)["previous-card"]).to eq(card_id(neighbor))
      expect(stream_for(moved)["previous-card"]).not_to eq(card_id(far))
    end

    it "reads the committed order, not the position it holds in memory" do
      user = create(:user)
      project = create(:issues_project, user:)
      first = create(:issue, user:, project:)
      second = create(:issue, user:, project:)
      order(first, second)
      stale = Issue.find(second.id)
      second.reposition(target: first, side: "before")

      described_class.issue_changed(stale)

      expect(stream_for(second)["previous-card"]).to be_nil
      expect(stale.position).not_to eq(second.reload.position)
    end

    it "shows an HTML title as literal text" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:, title: "<b>&")

      described_class.issue_changed(issue)

      update = stream_for(issue)
      expect(update.raw).to include("&lt;b&gt;&amp;")
      expect(update.card).to have_no_css("b")
      expect(update.card).to have_text("<b>&")
    end

    it "renders the Labels of the Issue" do
      user = create(:user)
      issue = create(:issue, :with_labels, user:)

      described_class.issue_changed(issue)

      expect(stream_for(issue).card).to have_text("Bug")
    end

    it "keeps the Blocked indicator on the Card of a Blocked Issue" do
      user = create(:user)
      project = create(:issues_project, user:)
      blocker = create(:issue, user:, project:)
      issue = create(:issue, user:, project:)
      create(:issues_link, source_issue: blocker, target_issue: issue)

      described_class.issue_changed(issue)

      card = stream_for(issue).card
      expect(card).to have_css("[data-role=blocked-indicator]")
      expect(card).to have_css("[data-role=blocked-text]", visible: :all)
    end

    it "leaves the indicator off the Card of an Issue with no blocker" do
      user = create(:user)
      issue = create(:issue, user:)

      described_class.issue_changed(issue)

      card = stream_for(issue).card
      expect(card).to have_css("##{card_id(issue)}")
      expect(card).to have_no_css("[data-role=blocked-indicator]")
    end

    it "sends to the stream of the owner only" do
      user = create(:user)
      other = create(:user)
      issue = create(:issue, user:)

      described_class.issue_changed(issue)

      expect(live_updates(user).size).to eq(1)
      expect(live_updates(other)).to be_empty
    end

    it "logs a warning and does not raise when the broadcast raises" do
      issue = create(:issue)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      expect { described_class.issue_changed(issue) }.not_to raise_error

      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{issue.id} broadcast failed: cable down")
    end

    it "logs a warning and does not raise when the Issue is gone" do
      issue = create(:issue)
      issue.destroy!
      allow(Rails.logger).to receive(:warn)

      expect { described_class.issue_changed(issue) }.not_to raise_error

      expect(Rails.logger).to have_received(:warn)
        .with(a_string_starting_with("Issue #{issue.id} broadcast failed:"))
    end
  end
end

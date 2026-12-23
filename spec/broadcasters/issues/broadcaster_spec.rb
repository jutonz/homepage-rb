require "rails_helper"

RSpec.describe Issues::Broadcaster do
  def stream_for(issue) = card_update(issue.user)

  def actions(user) = live_updates(user).map { [it["action"], it["target"]] }

  def card_actions(user)
    actions(user).select { it.first.in?(%w[place_card update_card]) }
  end

  def card_messages(user)
    live_updates(user).reject do
      it["target"].to_s.start_with?("sub_issues_container_", "link_rows_")
    end
  end

  def select_sql(&)
    queries = []
    counter = ->(*_args, payload) { queries << payload[:sql] }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &)
    queries.grep(/\ASELECT/)
  end

  def block(blocker, blocked)
    create(:issues_link, source_issue: blocker, target_issue: blocked)
  end

  def card_id(issue) = Issues::IssueCardComponent.target_id(issue)

  def link_rows_target(issue) = Issues::LinkRowsComponent.target_id(issue)

  def order(*issues)
    issues.each_with_index do |issue, i|
      issue.update_columns(position: 100 + i * 10)
    end
  end

  def latest_description(issue)
    target = Issues::DescriptionComponent.target_id(issue)
    page_updates(issue.user).select { it["target"] == target }.last.card
  end

  def paths = Rails.application.routes.url_helpers

  def card(issue)
    "#description_issue_#{issue.id}.border.border-line.bg-surface.p-4"
  end

  describe ".issue_changed" do
    it "refreshes the palette parent action after a parent change" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      issue = create(:issue, user:, project:)
      issue.update!(parent:)

      described_class.issue_changed(issue)

      action = live_updates(user).find do
        it["target"] == Issues::PaletteParentActionComponent.target_id(issue)
      end
      chip = live_updates(user).find do
        it["target"] == Issues::PaletteParentActionComponent.chip_id(issue)
      end
      expect(action["action"]).to eq("replace")
      expect(action.card).to have_button("Change parent", visible: :all)
      expect(chip["action"]).to eq("update")
      expect(chip.card.text).to eq("Change parent")
    end

    it "sends no palette message for an Issue created under a parent" do
      parent = create(:issue)
      issue = create(
        :issue, user: parent.user, project: parent.project, parent:
      )

      described_class.issue_changed(issue)

      targets = live_updates(issue.user).map { it["target"] }
      expect(targets).not_to include(
        Issues::PaletteParentActionComponent.target_id(issue)
      )
    end

    it "sends no palette message when the parent did not change" do
      issue = create(:issue)
      issue.reload.update!(title: "New")

      described_class.issue_changed(issue)

      targets = live_updates(issue.user).map { it["target"] }
      expect(targets).not_to include(
        Issues::PaletteParentActionComponent.target_id(issue)
      )
    end

    it "sends the Card, header, description and panel messages in order" do
      issue = create(:issue, title: "Hello", description: "**bold** text")

      described_class.issue_changed(issue)

      updates = live_updates(issue.user)
      expect(updates.map { it["action"] })
        .to eq(%w[place_card replace replace update])
      expect(updates.map { it["target"] }).to eq(
        [
          Issues::BoardComponent.column_id(issue.project, issue.status),
          Issues::HeaderTitleComponent.target_id(issue),
          Issues::DescriptionComponent.target_id(issue),
          Issues::PropertiesPanelComponent.container_id(issue)
        ]
      )
      expect(updates.map { it["method"] }).to eq([nil, nil, nil, "morph"])
      updates.each do |update|
        expect(update.raw).to start_with("<turbo-stream")
        expect(update.raw).not_to include("<html")
      end
      expect(updates[1].card.text.squish).to eq("#{issue.identifier} Hello")
      expect(updates[2].card).to have_css("strong", text: "bold")
      expect(updates[3].card).to have_css("#issue_properties")
      expect(updates[3].card).to have_text(issue.project.name)
      expect(updates[3].card).to have_text(issue.branch_name)
    end

    it "shows an HTML title as text in the header message" do
      issue = create(:issue, title: "<b>&")

      described_class.issue_changed(issue)

      header = page_updates(issue.user).first
      expect(header.raw).to include("&lt;b&gt;&amp;")
      expect(header.card).to have_no_css("b")
      expect(header.card).to have_text("<b>&")
    end

    it "shows each changed field in the panel message" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:, title: "Mom")
      issue = create(
        :issue, :with_labels, user:, project:, parent:, status: :in_review,
        pr_url: "https://github.com/a/b/pull/77"
      )

      described_class.issue_changed(issue)

      panel = panel_update(user).card
      expect(panel).to have_panel_status("In Review")
      expect(panel).to have_text("Mom")
      expect(panel).to have_panel_label("Bug")
      expect(panel).to have_text("#77")
    end

    it "sends no description text for a blank description" do
      issue = create(:issue, description: "Old words")
      issue.update!(description: "")

      described_class.issue_changed(issue)

      replaced = latest_description(issue)
      expect(page_updates(issue.user).second.card).to have_no_text("Old words")
      expect(replaced).to have_css("#description_issue_#{issue.id}")
      expect(replaced).to have_no_css(".border, .bg-surface, .p-4, .prose")
    end

    it "draws the card on a description added where there was none" do
      issue = create(:issue, description: "")
      issue.update!(description: "First")

      described_class.issue_changed(issue)

      expect(latest_description(issue))
        .to have_css("#{card(issue)} > .prose", text: "First")
    end

    it "keeps the card on a changed description" do
      issue = create(:issue, description: "First")
      issue.update!(description: "Second")

      described_class.issue_changed(issue)

      expect(latest_description(issue))
        .to have_css("#{card(issue)} > .prose", text: "Second")
    end

    it "drops the card when the description turns whitespace only" do
      issue = create(:issue, description: "First")
      issue.update!(description: "  \n ")

      described_class.issue_changed(issue)

      replaced = latest_description(issue)
      expect(replaced).to have_css("#description_issue_#{issue.id}")
      expect(replaced).to have_no_css(".border, .bg-surface, .p-4, .prose")
    end

    it "places the Card in its column after the neighbor Card" do
      user = create(:user)
      project = create(:issues_project, user:)
      below = create(:issue, user:, project:, status: :ready)
      moved = create(:issue, user:, project:, status: :ready)
      above = create(:issue, user:, project:, status: :ready)
      order(below, moved, above)

      described_class.issue_changed(moved)

      stream = stream_for(moved)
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

      expect(live_updates(user).size).to eq(4)
      expect(live_updates(other)).to be_empty
    end

    it "reads the Issue under a row lock inside a transaction" do
      issue = create(:issue)
      statements = []
      subscriber = ActiveSupport::Notifications
        .subscribe("sql.active_record") { statements << it.payload[:sql] }
      allow(Turbo::StreamsChannel).to receive(:broadcast_action_to)
        .and_wrap_original do |original, *args, **options|
          statements << :broadcast
          original.call(*args, **options)
        end

      described_class.issue_changed(issue)

      ActiveSupport::Notifications.unsubscribe(subscriber)
      lock = statements.index { it.to_s.match?(/FROM "issues".*FOR UPDATE/) }
      expect(lock).to be_present
      expect(statements[...lock])
        .to include(a_string_starting_with("SAVEPOINT"))
      release = statements.rindex do
        it.to_s.start_with?("RELEASE SAVEPOINT")
      end
      expect(release).to be_present
      expect(statements[lock..release].count(:broadcast)).to eq(4)
      expect(release).to be > statements.rindex(:broadcast)
      expect(statements.count(:broadcast)).to eq(4)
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

    it "sends the Card and its panel in one place_card message" do
      user = create(:user)
      project = create(:issues_project, user:)
      blocker = create(:issue, user:, project:, title: "Holder")
      issue = create(:issue, user:, project:)
      block(blocker, issue)

      described_class.issue_changed(issue)

      stream = stream_for(issue)
      panel_id = Issues::BlockersPanelComponent.panel_id(issue)
      expect(stream["action"]).to eq("place_card")
      expect(stream["panels"]).to eq(
        "#{panel_id} #{Issues::SubIssuesPanelComponent.panel_id(issue)}"
      )
      expect(stream.card).to have_css("##{card_id(issue)}")
      expect(stream.card).to have_css(
        "##{panel_id}", text: "Holder", visible: :all
      )
    end

    it "sends both panel ids and no panel for an Issue with no blocker" do
      user = create(:user)
      issue = create(:issue, user:)

      described_class.issue_changed(issue)

      stream = stream_for(issue)
      expect(stream["panels"]).to eq(
        [
          Issues::BlockersPanelComponent.panel_id(issue),
          Issues::SubIssuesPanelComponent.panel_id(issue)
        ].join(" ")
      )
      expect(stream.card).to have_css("##{card_id(issue)}")
      expect(stream.card).to have_no_css(
        "[data-role=blockers-panel], [data-role=sub-issues-panel]",
        visible: :all
      )
    end

    it "updates the Cards that the Issue Blocks after placing its Card" do
      user = create(:user)
      project = create(:issues_project, user:)
      blocker = create(:issue, user:, project:, status: :done)
      first = create(:issue, user:, project:)
      second = create(:issue, user:, project:)
      bystander = create(:issue, user:, project:)
      block(blocker, first)
      block(blocker, second)
      block(bystander, create(:issue, user:, project:))

      described_class.issue_changed(blocker)

      expect(card_actions(user)).to contain_exactly(
        ["place_card", Issues::BoardComponent.column_id(project, "done")],
        ["update_card", card_id(first)],
        ["update_card", card_id(second)]
      )
      expect(live_updates(user).first["action"]).to eq("place_card")
      expect(actions(user)).not_to include(
        ["update_card", card_id(bystander)]
      )
    end

    it "gives each Blocked Card the blockers that are open now" do
      user = create(:user)
      project = create(:issues_project, user:)
      closed = create(:issue, user:, project:, status: :done, title: "Gone")
      open = create(:issue, user:, project:, status: :ready, title: "Stays")
      waits = create(:issue, user:, project:)
      block(closed, waits)
      block(open, waits)

      described_class.issue_changed(closed)

      update = live_updates(user).find { it["action"] == "update_card" }
      panel_id = Issues::BlockersPanelComponent.panel_id(waits)
      expect(update["target"]).to eq(card_id(waits))
      expect(update["board"]).to eq(Issues::BoardComponent.target_id(project))
      expect(update["panels"]).to eq(
        "#{panel_id} #{Issues::SubIssuesPanelComponent.panel_id(waits)}"
      )
      expect(update.raw).to start_with("<turbo-stream")
      expect(update.raw).not_to include("<html")
      expect(update.card).to have_css("[data-role=blocked-indicator]")
      expect(update.card).to have_css(
        "##{panel_id}", text: "Stays", visible: :all
      )
      expect(update.card).to have_no_css(
        "##{panel_id}", text: "Gone", visible: :all
      )
    end

    it "sends a Card with no indicator and no panel when the last blocker " \
      "closes" do
      user = create(:user)
      project = create(:issues_project, user:)
      blocker = create(:issue, user:, project:, status: :done)
      waits = create(:issue, user:, project:)
      block(blocker, waits)

      described_class.issue_changed(blocker)

      update = live_updates(user).find { it["action"] == "update_card" }
      expect(update.card).to have_css("##{card_id(waits)}")
      expect(update.card).to have_no_css(
        "[data-role=blocked-indicator]", visible: :all
      )
      expect(update.card).to have_no_css(
        "[data-role=blockers-panel]", visible: :all
      )
    end

    it "sends the new title of an open blocker to the Cards it Blocks" do
      user = create(:user)
      project = create(:issues_project, user:)
      blocker = create(:issue, user:, project:, title: "Renamed")
      waits = create(:issue, user:, project:)
      block(blocker, waits)

      described_class.issue_changed(blocker)

      update = live_updates(user).find { it["action"] == "update_card" }
      expect(update.card).to have_css(
        "[data-role=blockers-panel]", text: "Renamed", visible: :all
      )
    end

    it "sends the new status icon of an open blocker" do
      user = create(:user)
      project = create(:issues_project, user:)
      blocker = create(:issue, user:, project:, status: :in_progress)
      waits = create(:issue, user:, project:)
      block(blocker, waits)

      described_class.issue_changed(blocker)

      expect(updated_card(user, waits).card).to have_css(
        "[data-role=blockers-panel] [data-status-icon=in_progress]",
        visible: :all
      )
    end

    it "shows no indicator for a blocker of another Project" do
      user = create(:user)
      project = create(:issues_project, user:)
      other = create(:issues_project, user:)
      blocker = create(:issue, user:, project: other)
      waits = create(:issue, user:, project:)
      block(blocker, waits)

      described_class.issue_changed(blocker)

      update = live_updates(user).find { it["action"] == "update_card" }
      expect(update["target"]).to eq(card_id(waits))
      expect(update.card).to have_no_css(
        "[data-role=blocked-indicator]", visible: :all
      )
    end

    it "sends nothing about an Issue that a Related link joins" do
      user = create(:user)
      issue = create(:issue, user:)
      create(:issues_link, :related, source_issue: issue)

      described_class.issue_changed(issue)

      expect(card_actions(user).map(&:first)).to eq(["place_card"])
    end

    it "logs a warning and does not raise when the update raises" do
      user = create(:user)
      project = create(:issues_project, user:)
      blocker = create(:issue, user:, project:)
      block(blocker, create(:issue, user:, project:))
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      expect { described_class.issue_changed(blocker) }.not_to raise_error

      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{blocker.id} broadcast failed: cable down")
    end

    it "loads the Labels of the updated Cards with no query per Card" do
      user = create(:user)
      project = create(:issues_project, user:)
      blocker = create(:issue, user:, project:)
      bug = create(:issues_label, user:, name: "Bug")
      create_list(:issue, 3, user:, project:).each do |waiting|
        block(blocker, waiting)
        create(:issues_issue_label, issue: waiting, label: bug)
      end
      queries = []
      counter = ->(*_args, payload) { queries << payload[:sql] }

      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") do
        described_class.issue_changed(blocker)
      end

      label_loads = queries.grep(/FROM "issues_labels"|FROM "labels"/)
      expect(label_loads.size).to eq(4)
      expect(card_actions(user).size).to eq(4)
    end

    it "appends each entry to the Timeline list after the page messages" do
      issue = create(:issue)
      first = create(:issues_activity_entry, issue:)
      second = create(:issues_activity_entry, :pr_url_changed, issue:)

      described_class.issue_changed(issue, entries: [first, second])

      expect(live_update_actions(issue.user))
        .to eq(%w[place_card replace replace update append append])
      appends = timeline_appends(issue.user)
      expect(appends.map { it["target"] }).to all(
        eq(Issues::TimelineComponent.list_id(issue))
      )
      expect(appends.map { it.card.find("li")[:id] }).to eq(
        [
          ActionView::RecordIdentifier.dom_id(first),
          ActionView::RecordIdentifier.dom_id(second)
        ]
      )
      expect(appends.first.card).to have_text("Changed the status")
    end

    it "sends no append when it has no entries" do
      issue = create(:issue)
      create(:issues_activity_entry, issue:)

      described_class.issue_changed(issue)

      expect(live_update_actions(issue.user))
        .to eq(LiveUpdates::ALL_ACTIONS)
      expect(timeline_appends(issue.user)).to be_empty
    end

    it "appends an entry inside the Issue row lock" do
      issue = create(:issue)
      entry = create(:issues_activity_entry, issue:)
      statements = []
      subscriber = ActiveSupport::Notifications
        .subscribe("sql.active_record") { statements << it.payload[:sql] }
      allow(Turbo::StreamsChannel).to receive(:broadcast_append_to) do
        statements << "APPEND"
      end

      described_class.issue_changed(issue, entries: [entry])

      ActiveSupport::Notifications.unsubscribe(subscriber)
      lock = statements.index { it.match?(/FROM "issues".*FOR UPDATE/) }
      release = statements.index { it.start_with?("RELEASE SAVEPOINT") }
      append = statements.index("APPEND")
      expect(lock).to be < append
      expect(append).to be < release
    end

    it "logs a warning and does not raise when an append fails" do
      issue = create(:issue)
      entry = create(:issues_activity_entry, issue:)
      allow(Turbo::StreamsChannel).to receive(:broadcast_append_to)
        .and_raise(RuntimeError, "cable down")
      allow(Rails.logger).to receive(:warn)

      expect { described_class.issue_changed(issue, entries: [entry]) }
        .not_to raise_error

      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{issue.id} broadcast failed: cable down")
    end
  end

  describe "Sub-issue progress" do
    def ring(update, parent)
      update.card.find(
        "##{card_id(parent)} [data-role=sub-issue-progress-arc]",
        visible: :all
      )["stroke-dasharray"]
    end

    def parent_updates(user, parent)
      live_updates(user).select do
        it["action"] == "update_card" && it["target"] == card_id(parent)
      end
    end

    it "updates the Parent's ring and panel when a Sub-issue changes" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:, title: "Part")
      create(:issue, user:, project:, parent:)
      bystander = create(:issue, user:, project:)
      create(:issue, user:, project:, parent: bystander)
      child.update!(status: :done, title: "Renamed")

      described_class.issue_changed(child)

      update = parent_updates(user, parent).sole
      expect(update["board"]).to eq(Issues::BoardComponent.target_id(project))
      expect(update["panels"]).to eq(
        [
          Issues::BlockersPanelComponent.panel_id(parent),
          Issues::SubIssuesPanelComponent.panel_id(parent)
        ].join(" ")
      )
      expect(ring(update, parent)).to eq("18.85 37.699")
      expect(update.card).to have_css(
        "##{Issues::SubIssuesPanelComponent.panel_id(parent)}",
        text: "Renamed", visible: :all
      )
      expect(update.card).to have_css(
        "[data-role=sub-issues-text]",
        text: ", 1 of 2 Sub-issues closed", visible: :all
      )
      expect(parent_updates(user, bystander)).to be_empty
    end

    it "keeps the ring on the Card of a changed Parent" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:, status: :done)
      create(:issue, user:, project:, parent:, status: :done)
      create(:issue, user:, project:, parent:)

      described_class.issue_changed(parent)

      stream = stream_for(parent)
      expect(stream["action"]).to eq("place_card")
      expect(ring(stream, parent)).to eq("18.85 37.699")
      expect(stream.card).to have_css(
        "##{Issues::SubIssuesPanelComponent.panel_id(parent)}",
        visible: :all
      )
      expect(parent_updates(user, parent)).to be_empty
    end

    it "keeps the ring on the Card of an Issue that a change unblocks" do
      user = create(:user)
      project = create(:issues_project, user:)
      blocker = create(:issue, user:, project:, status: :done)
      waits = create(:issue, user:, project:)
      create(:issue, user:, project:, parent: waits, status: :done)
      block(blocker, waits)

      described_class.issue_changed(blocker)

      update = parent_updates(user, waits).sole
      expect(ring(update, waits)).to eq("37.699 37.699")
    end

    it "sends one update for a Parent that the changed Issue also Blocks" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:)
      block(child, parent)

      described_class.issue_changed(child)

      update = parent_updates(user, parent).sole
      expect(update.card).to have_css("[data-role=blocked-indicator]")
      expect(update.card).to have_css(
        "[data-role=sub-issues-text]",
        text: ", 0 of 1 Sub-issues closed", visible: :all
      )
    end

    it "preloads the Labels and Project of each Parent it sends" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:)
      sent = []
      allow(Issues::LiveCardComponent).to receive(:new)
        .and_wrap_original do |original, **args|
          sent << args[:issue]
          original.call(**args)
        end

      described_class.issue_changed(child)

      loaded = sent.find { it.id == parent.id }
      expect(loaded.association(:labels)).to be_loaded
      expect(loaded.association(:project)).to be_loaded
    end

    it "keeps the Blocked indicator on a Parent that a Sub-issue update " \
      "refreshes" do
      user = create(:user)
      project = create(:issues_project, user:)
      holder = create(:issue, user:, project:, title: "Holder")
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:)
      block(holder, parent)

      described_class.issue_changed(child)

      update = parent_updates(user, parent).sole
      expect(update.card).to have_css("[data-role=blocked-indicator]")
      expect(update.card).to have_css(
        "##{Issues::BlockersPanelComponent.panel_id(parent)}",
        text: "Holder", visible: :all
      )
    end

    it "gives a Parent its first ring when its first Sub-issue is created" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:)

      described_class.issue_changed(child)

      update = parent_updates(user, parent).sole
      expect(update.card).to have_css("[data-role=sub-issue-progress]")
      expect(update.card).to have_css(
        "##{Issues::SubIssuesPanelComponent.panel_id(parent)}",
        visible: :all
      )
    end

    it "sends no Parent update for an Issue with no Parent" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:)
      create(:issue, user:, project:, parent: create(:issue, user:, project:))

      described_class.issue_changed(issue)

      expect(stream_for(issue)["action"]).to eq("place_card")
      expect(actions(user)).not_to include(
        a_collection_including("update_card")
      )
    end

    it "updates the old and the new Parent when a Sub-issue moves" do
      user = create(:user)
      project = create(:issues_project, user:)
      old_parent = create(:issue, user:, project:)
      new_parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent: old_parent)
      create(:issue, user:, project:, parent: old_parent, status: :done)
      child.update!(parent: new_parent)

      described_class.issue_changed(child)

      old_update = parent_updates(user, old_parent).sole
      new_update = parent_updates(user, new_parent).sole
      expect(ring(old_update, old_parent)).to eq("37.699 37.699")
      expect(new_update.card).to have_css(
        "##{Issues::SubIssuesPanelComponent.panel_id(new_parent)}",
        text: child.title, visible: :all
      )
    end

    it "updates the old Parent when a Sub-issue loses its Parent" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:)
      child.update!(parent: nil)

      described_class.issue_changed(child)

      update = parent_updates(user, parent).sole
      expect(update.card).to have_no_css(
        "[data-role=sub-issue-progress]", visible: :all
      )
      expect(update.card).to have_no_css(
        "[data-role=sub-issues-panel]", visible: :all
      )
      expect(update["panels"]).to include(
        Issues::SubIssuesPanelComponent.panel_id(parent)
      )
    end

    it "loads the Sub-issues of every sent Card in one query" do
      user = create(:user)
      project = create(:issues_project, user:)
      blocker = create(:issue, user:, project:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:)
      create_list(:issue, 3, user:, project:).each do |waiting|
        block(blocker, waiting)
        create(:issue, user:, project:, parent: waiting)
      end
      block(child, blocker)

      queries = select_sql { described_class.issue_changed(child) }

      loads = queries.grep(/"issues"\."parent_id" (IN|= ANY)/)
      expect(loads.size).to eq(1)
      expect(parent_updates(user, parent).size).to eq(1)
    end

    it "loads no Parent for an Issue with no Parent" do
      issue = create(:issue)

      queries = select_sql { described_class.issue_changed(issue) }

      expect(queries.grep(/"issues"\."id" IS NULL/)).to be_empty
    end
  end

  describe "row locks" do
    it "locks each Issue of link_changed in its own transaction" do
      first = create(:issue)
      second = create(:issue)
      statements = []
      subscriber = ActiveSupport::Notifications
        .subscribe("sql.active_record") { statements << it.payload[:sql] }

      described_class.link_changed(second, first)

      ActiveSupport::Notifications.unsubscribe(subscriber)
      locks = statements.each_index.select do
        statements[it].match?(/FROM "issues".*FOR UPDATE/)
      end
      savepoints = statements.each_index.select do
        statements[it].start_with?("SAVEPOINT")
      end
      releases = statements.each_index.select do
        statements[it].start_with?("RELEASE SAVEPOINT")
      end
      expect(locks.size).to eq(4)
      expect(savepoints.size).to eq(4)
      expect(releases.size).to eq(4)
      savepoints.zip(locks, releases).each_cons(2) do |earlier, later|
        expect(earlier.first).to be < earlier.second
        expect(earlier.second).to be < earlier.last
        expect(earlier.last).to be < later.first
      end
      reads = statements.each_index.select do
        statements[it].match?(/FROM "issues".*JOIN "?issues_links"?/)
      end
      first_read = reads.find { it > savepoints.first }
      second_read = reads.find { it > savepoints[1] }
      expect(locks.first).to be < first_read
      expect(first_read).to be < releases.first
      expect(locks[1]).to be < second_read
      expect(second_read).to be < releases[1]
    end
  end

  describe ".link_changed" do
    it "places both Cards, then updates the Cards that either one Blocks" do
      user = create(:user)
      project = create(:issues_project, user:)
      blocker = create(:issue, user:, project:, status: :ready)
      waits = create(:issue, user:, project:)
      other = create(:issue, user:, project:, status: :ready)
      downstream = create(:issue, user:, project:)
      block(other, downstream)
      bystander = create(:issue, user:, project:)

      described_class.link_changed(blocker, other)

      ready = Issues::BoardComponent.column_id(project, "ready")
      expect(card_actions(user).map(&:first))
        .to eq(%w[place_card place_card update_card])
      expect(card_actions(user)).to contain_exactly(
        ["place_card", ready],
        ["place_card", ready],
        ["update_card", card_id(downstream)]
      )
      expect(actions(user)).not_to include(
        ["update_card", card_id(waits)],
        ["update_card", card_id(bystander)]
      )
    end

    it "sends one update for a Card that both Issues Block" do
      user = create(:user)
      project = create(:issues_project, user:)
      first = create(:issue, user:, project:)
      second = create(:issue, user:, project:)
      waits = create(:issue, user:, project:)
      block(first, waits)
      block(second, waits)

      described_class.link_changed(first, second)

      expect(actions(user).count(["update_card", card_id(waits)]))
        .to eq(1)
      expect(card_actions(user).map(&:first).count("place_card")).to eq(2)
    end

    it "does not send an update for an Issue that the link changed" do
      user = create(:user)
      project = create(:issues_project, user:)
      blocker = create(:issue, user:, project:)
      waits = create(:issue, user:, project:)
      block(blocker, waits)

      described_class.link_changed(blocker, waits)

      expect(card_actions(user).map(&:first))
        .to eq(%w[place_card place_card])
    end

    it "shows the Blocked indicator that a new Blocks link adds" do
      user = create(:user)
      project = create(:issues_project, user:)
      blocker = create(:issue, user:, project:, title: "Holder")
      waits = create(:issue, user:, project:)
      block(blocker, waits)

      described_class.link_changed(blocker, waits)

      placed = live_updates(user).find do
        it.card.has_css?("##{card_id(waits)}")
      end
      expect(placed.card).to have_css("[data-role=blocked-indicator]")
      expect(placed.card).to have_css(
        "[data-role=blockers-panel]", text: "Holder", visible: :all
      )
    end

    it "shows no indicator for a new Blocks link whose blocker is closed" do
      user = create(:user)
      project = create(:issues_project, user:)
      blocker = create(:issue, user:, project:, status: :done)
      waits = create(:issue, user:, project:)
      block(blocker, waits)

      described_class.link_changed(blocker, waits)

      expect(placed_update(user, waits).card)
        .to have_no_css("[data-role=blocked-indicator]", visible: :all)
    end

    it "shows no indicator for a Blocks link across Projects" do
      user = create(:user)
      blocker = create(:issue, user:, status: :ready)
      waits = create(:issue, user:)
      block(blocker, waits)

      described_class.link_changed(blocker, waits)

      expect(card_actions(user).map(&:first))
        .to eq(%w[place_card place_card])
      expect(placed_update(user, waits).card)
        .to have_no_css("[data-role=blocked-indicator]", visible: :all)
    end

    it "shows no indicator for a Related link" do
      user = create(:user)
      project = create(:issues_project, user:)
      a = create(:issue, user:, project:, status: :ready)
      b = create(:issue, user:, project:)
      create(:issues_link, :related, source_issue: a, target_issue: b)

      described_class.link_changed(a, b)

      expect(card_actions(user).map(&:first))
        .to eq(%w[place_card place_card])
      expect(placed_update(user, b).card)
        .to have_no_css("[data-role=blocked-indicator]", visible: :all)
    end

    it "places a Card once when both arguments name the same Issue" do
      user = create(:user)
      issue = create(:issue, user:)

      described_class.link_changed(issue, issue)

      expect(card_actions(user).map(&:first)).to eq(%w[place_card])
      expect(link_rows_updates(user, issue).size).to eq(1)
    end

    it "sends to the stream of the owner only" do
      user = create(:user)
      other_user = create(:user)
      a = create(:issue, user:)
      b = create(:issue, user:)

      described_class.link_changed(a, b)

      expect(live_updates(user).size).to eq(4)
      expect(live_updates(other_user)).to be_empty
    end

    it "logs a warning that names the first Issue when the broadcast raises" do
      a, b = create_pair(:issue)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      expect { described_class.link_changed(a, b) }.not_to raise_error

      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{a.id} broadcast failed: cable down")
    end

    it "logs a warning and does not raise when an Issue is gone" do
      a, b = create_pair(:issue)
      b.destroy!
      allow(Rails.logger).to receive(:warn)

      expect { described_class.link_changed(a, b) }.not_to raise_error

      expect(Rails.logger).to have_received(:warn)
        .with(a_string_starting_with("Issue #{a.id} broadcast failed:"))
    end

    it "appends each entry to the list of its own Issue" do
      user = create(:user)
      first, second = create_pair(:issue, user:)
      entries = [
        create(:issues_activity_entry, :link_added, issue: first),
        create(:issues_activity_entry, :link_added, issue: second)
      ]

      described_class.link_changed(first, second, entries:)

      appends = timeline_appends(user)
      expect(appends.map { it["target"] }).to eq(
        [
          Issues::TimelineComponent.list_id(first),
          Issues::TimelineComponent.list_id(second)
        ]
      )
      expect(appends.map { it.card.find("li")[:id] }).to eq(
        entries.map { ActionView::RecordIdentifier.dom_id(it) }
      )
      expect(live_update_actions(user).first(2))
        .to eq(%w[place_card place_card])
    end

    it "sends no append when it has no entries" do
      user = create(:user)
      first, second = create_pair(:issue, user:)
      create(:issues_activity_entry, :link_added, issue: first)

      described_class.link_changed(first, second)

      expect(live_updates(user)).not_to be_empty
      expect(timeline_appends(user)).to be_empty
    end

    it "logs a warning and does not raise when an append fails" do
      first, second = create_pair(:issue)
      entry = create(:issues_activity_entry, :link_added, issue: first)
      allow(Turbo::StreamsChannel).to receive(:broadcast_append_to)
        .and_raise(RuntimeError, "cable down")
      allow(Rails.logger).to receive(:warn)

      expect do
        described_class.link_changed(first, second, entries: [entry])
      end.not_to raise_error

      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{first.id} broadcast failed: cable down")
    end
  end

  describe ".comment_added" do
    it "appends the Comment to the Timeline list of its Issue" do
      comment = create(:issues_comment, body: "Hello **there**")

      described_class.comment_added(comment)

      append = timeline_appends(comment.issue.user).sole
      expect(append["target"])
        .to eq(Issues::TimelineComponent.list_id(comment.issue))
      expect(append.card).to have_css(
        "li##{Issues::CommentComponent.item_id(comment)} strong",
        text: "there"
      )
      expect(live_updates(comment.issue.user).size).to eq(1)
    end

    it "sends nothing to another user" do
      comment = create(:issues_comment)
      other = create(:user)

      described_class.comment_added(comment)

      expect(timeline_appends(comment.issue.user).size).to eq(1)
      expect(live_updates(other)).to be_empty
    end

    it "appends inside the Issue row lock" do
      comment = create(:issues_comment)

      statements = capture_statements(:broadcast_append_to) do
        described_class.comment_added(comment)
      end

      expect(statements.lock).to be < statements.broadcast
      expect(statements.broadcast).to be < statements.release
    end

    it "checks that the Comment exists while it holds the Issue row lock" do
      comment = create(:issues_comment)

      statements = capture_statements(:broadcast_append_to) do
        described_class.comment_added(comment)
      end

      check = statements.query(/SELECT 1 .*FROM "issues_comments"/)
      expect(statements.lock).to be < check
      expect(check).to be < statements.release
    end

    it "logs a warning that names the Issue and does not raise" do
      comment = create(:issues_comment)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      expect { described_class.comment_added(comment) }.not_to raise_error

      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{comment.issue.id} broadcast failed: cable down")
    end

    it "sends no append for a Comment deleted before it takes the lock" do
      comment = create(:issues_comment)
      comment.destroy!

      described_class.comment_added(comment)

      expect(live_updates(comment.issue.user)).to be_empty
    end

    it "sends the removal after the append of the same Comment" do
      comment = create(:issues_comment)
      described_class.comment_added(comment)
      comment.destroy!

      described_class.comment_deleted(comment)

      expect(live_update_actions(comment.issue.user))
        .to eq(%w[append remove])
    end
  end

  describe ".comment_deleted" do
    it "removes the Timeline item of the Comment, and nothing else" do
      comment = create(:issues_comment)
      other = create(:user)
      comment.destroy!

      described_class.comment_deleted(comment)

      removal = timeline_removals(comment.issue.user).sole
      expect(removal["target"])
        .to eq(Issues::CommentComponent.item_id(comment))
      expect(live_updates(comment.issue.user).size).to eq(1)
      expect(live_updates(other)).to be_empty
    end

    it "removes inside the Issue row lock" do
      comment = create(:issues_comment)
      comment.destroy!

      statements = capture_statements(:broadcast_remove_to) do
        described_class.comment_deleted(comment)
      end

      expect(statements.lock).to be < statements.broadcast
      expect(statements.broadcast).to be < statements.release
    end

    it "logs a warning that names the Issue and does not raise" do
      comment = create(:issues_comment)
      comment.destroy!
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      expect { described_class.comment_deleted(comment) }.not_to raise_error

      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{comment.issue.id} broadcast failed: cable down")
    end

    it "logs a warning when taking the Issue row lock fails" do
      comment = create(:issues_comment)
      comment.destroy!
      allow(Issue).to receive(:lock).and_raise(RuntimeError, "lock down")
      allow(Rails.logger).to receive(:warn)

      expect { described_class.comment_deleted(comment) }.not_to raise_error

      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{comment.issue.id} broadcast failed: lock down")
      expect(live_updates(comment.issue.user)).to be_empty
    end
  end

  describe ".comment_edited" do
    it "morphs the Comment item in place with its new body and mark" do
      comment = create(
        :issues_comment,
        body: "Old",
        created_at: 1.hour.ago,
        updated_at: 1.hour.ago
      )
      comment.update!(body: "New **body**")

      described_class.comment_edited(comment)

      update = comment_updates(comment.issue.user, comment).sole
      expect(update["action"]).to eq("replace")
      expect(update["method"]).to eq("morph")
      expect(update.card).to have_css(
        "li##{Issues::CommentComponent.item_id(comment)} strong",
        text: "body"
      )
      expect(update.card).to have_text("edited")
      expect(live_updates(comment.issue.user).size).to eq(1)
    end

    it "sends nothing to another user" do
      comment = create(:issues_comment, body: "Old")
      other = create(:user)
      comment.update!(body: "New")

      described_class.comment_edited(comment)

      expect(comment_updates(comment.issue.user, comment).size).to eq(1)
      expect(live_updates(other)).to be_empty
    end

    it "sends nothing when the save changed no column" do
      comment = create(:issues_comment, body: "a\nb")
      comment.update!(body: "a\r\nb")

      described_class.comment_edited(comment)

      expect(comment.saved_changes).to be_empty
      expect(live_updates(comment.issue.user)).to be_empty
    end

    it "replaces inside the Issue row lock" do
      comment = create(:issues_comment, body: "Old")
      comment.update!(body: "New")
      statements = []
      subscriber = ActiveSupport::Notifications
        .subscribe("sql.active_record") { statements << it.payload[:sql] }
      allow(Turbo::StreamsChannel).to receive(:broadcast_replace_to) do
        statements << "REPLACE"
      end

      described_class.comment_edited(comment)

      ActiveSupport::Notifications.unsubscribe(subscriber)
      lock = statements.index { it.match?(/FROM "issues".*FOR UPDATE/) }
      release = statements.index { it.start_with?("RELEASE SAVEPOINT") }
      replace = statements.index("REPLACE")
      expect(lock).to be < replace
      expect(replace).to be < release
    end

    it "logs a warning that names the Issue and does not raise" do
      comment = create(:issues_comment, body: "Old")
      comment.update!(body: "New")
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      expect { described_class.comment_edited(comment) }.not_to raise_error

      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{comment.issue.id} broadcast failed: cable down")
    end
  end

  describe ".issue_deleted" do
    def delete_with_broadcast(issue)
      described_class.issue_deleted(issue) { issue.destroy! }
    end

    it "locks each blocked Issue in its own transaction" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:)
      first = create(:issue, user:, project:)
      second = create(:issue, user:, project:)
      create(:issues_link, source_issue: issue, target_issue: first)
      create(:issues_link, source_issue: issue, target_issue: second)
      statements = []
      subscriber = ActiveSupport::Notifications
        .subscribe("sql.active_record") { statements << it.payload[:sql] }

      described_class.issue_deleted(issue) do
        issue.destroy!
        statements.clear
      end

      ActiveSupport::Notifications.unsubscribe(subscriber)
      indexes = ->(pattern) do
        statements.each_index.select { statements[it].match?(pattern) }
      end
      savepoints = indexes.call(/\ASAVEPOINT/)
      locks = indexes.call(/FROM "issues".*FOR UPDATE/)
      reads = indexes.call(/FROM "issues".*JOIN "?issues_links"?/)
      releases = indexes.call(/\ARELEASE SAVEPOINT/)
      expect(savepoints.size).to eq(4)
      expect(locks.size).to eq(4)
      expect(releases.size).to eq(4)
      transactions = savepoints.zip(locks, releases).first(2)
      transactions.each do |savepoint, lock, release|
        read = reads.find { it > lock }
        expect(savepoint).to be < lock
        expect(lock).to be < read
        expect(read).to be < release
      end
      expect(releases.first).to be < savepoints.last
    end

    it "removes the Card and the blockers list of the Issue" do
      user = create(:user)
      other = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:)
      bystander = create(:issue, user:, project:)
      create(:issue, user: other)

      delete_with_broadcast(issue)

      stream = live_updates(user).sole
      expect(Issue.exists?(issue.id)).to be(false)
      expect(Issue.exists?(bystander.id)).to be(true)
      expect(stream["action"]).to eq("remove")
      expect(stream["targets"]).to eq(
        "##{card_id(issue)}, " \
          "##{Issues::BlockersPanelComponent.panel_id(issue)}, " \
          "##{Issues::SubIssuesPanelComponent.panel_id(issue)}"
      )
      expect(live_updates(other)).to be_empty
    end

    it "re-places the Card that the Issue alone blocked, with no indicator" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:)
      blocked = create(:issue, user:, project:, status: :ready)
      create(:issues_link, source_issue: issue, target_issue: blocked)

      delete_with_broadcast(issue)

      updates = card_messages(user)
      expect(updates.map { it["action"] }).to eq(%w[remove place_card])
      expect(updates.last["target"])
        .to eq(Issues::BoardComponent.column_id(project, "ready"))
      expect(updates.last.card).to have_css("##{card_id(blocked)}")
      expect(updates.last.card).to have_no_css("[data-role=blocked-indicator]")
    end

    it "keeps the indicator on a Card that has another open blocker" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:)
      second = create(:issue, user:, project:)
      blocked = create(:issue, user:, project:)
      create(:issues_link, source_issue: issue, target_issue: blocked)
      create(:issues_link, source_issue: second, target_issue: blocked)

      delete_with_broadcast(issue)

      card = card_messages(user).last.card
      expect(card).to have_css("[data-role=blocked-indicator]")
      expect(card).to have_css(
        "[data-role=blocked-text]", text: "blocked by 1 open Issue",
        visible: :all
      )
    end

    it "sends nothing for Issues that it blocks in another Project" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:)
      elsewhere = create(:issue, user:)
      create(:issues_link, source_issue: issue, target_issue: elsewhere)

      delete_with_broadcast(issue)

      updates = card_messages(user)
      expect(updates.map { it["action"] }).to eq(["remove"])
      expect(updates.sole.raw).not_to include(card_id(elsewhere))
      expect(link_rows_updates(user, elsewhere).size).to eq(1)
    end

    it "sends nothing for a Blocks link between two other Issues" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:)
      source = create(:issue, user:, project:)
      target = create(:issue, user:, project:)
      create(:issues_link, source_issue: source, target_issue: target)

      delete_with_broadcast(issue)

      expect(live_updates(user).map { it["action"] }).to eq(["remove"])
      expect(Issue.exists?(issue.id)).to be(false)
    end

    it "updates the Parent's ring when one of two Sub-issues is deleted" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      gone = create(:issue, user:, project:, parent:)
      create(:issue, user:, project:, parent:, status: :done)

      delete_with_broadcast(gone)

      expect(card_messages(user).map { it["action"] })
        .to eq(%w[remove update_card])
      update = card_messages(user).last
      expect(update["target"]).to eq(card_id(parent))
      expect(update.card).to have_css(
        "[data-role=sub-issue-progress-arc]", visible: :all
      )
      expect(update.card).to have_css(
        "[data-role=sub-issues-text]",
        text: ", 1 of 1 Sub-issues closed", visible: :all
      )
    end

    it "removes the ring and the panel of a Parent whose last Sub-issue " \
      "is deleted" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      gone = create(:issue, user:, project:, parent:)

      delete_with_broadcast(gone)

      update = card_messages(user).last
      expect(update["action"]).to eq("update_card")
      expect(update["target"]).to eq(card_id(parent))
      expect(update.card).to have_css("##{card_id(parent)}")
      expect(update.card).to have_no_css(
        "[data-role=sub-issue-progress]", visible: :all
      )
      expect(update.card).to have_no_css(
        "[data-role=sub-issues-panel]", visible: :all
      )
      expect(update["panels"]).to include(
        Issues::SubIssuesPanelComponent.panel_id(parent)
      )
    end

    it "updates the Parent and re-places the Cards a deleted Sub-issue " \
      "blocked" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      gone = create(:issue, user:, project:, parent:)
      blocked = create(:issue, user:, project:)
      block(gone, blocked)

      delete_with_broadcast(gone)

      expect(actions(user)).to contain_exactly(
        ["remove", nil],
        ["place_card", Issues::BoardComponent.column_id(project, "backlog")],
        ["update_card", card_id(parent)],
        ["update", Issues::SubIssuesComponent.container_id(parent)],
        ["replace", link_rows_target(blocked)]
      )
    end

    it "removes a deleted Parent's Card and panel, not its Sub-issues'" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:)

      delete_with_broadcast(parent)

      update = live_updates(user).sole
      expect(update["action"]).to eq("remove")
      expect(update["targets"]).to include(
        Issues::SubIssuesPanelComponent.panel_id(parent)
      )
      expect(actions(user)).not_to include(["update_card", card_id(child)])
      expect(child.reload.parent_id).to be_nil
    end

    it "updates the own Parent of a deleted Parent that is a Sub-issue" do
      user = create(:user)
      project = create(:issues_project, user:)
      grandparent = create(:issue, user:, project:)
      parent = create(:issue, user:, project:, parent: grandparent)
      create(:issue, user:, project:, parent:)

      delete_with_broadcast(parent)

      expect(actions(user)).to contain_exactly(
        ["remove", nil],
        ["update_card", card_id(grandparent)],
        ["update", Issues::SubIssuesComponent.container_id(grandparent)]
      )
    end

    it "removes a blocked Issue's Card and list and leaves its blocker" do
      user = create(:user)
      project = create(:issues_project, user:)
      blocker = create(:issue, user:, project:)
      issue = create(:issue, user:, project:)
      create(:issues_link, source_issue: blocker, target_issue: issue)
      allow(Rails.logger).to receive(:warn)

      delete_with_broadcast(issue)

      update = card_messages(user).sole
      expect(update["action"]).to eq("remove")
      expect(update["targets"]).to eq(
        "##{card_id(issue)}, " \
          "##{Issues::BlockersPanelComponent.panel_id(issue)}, " \
          "##{Issues::SubIssuesPanelComponent.panel_id(issue)}"
      )
      expect(link_rows_updates(user, blocker).size).to eq(1)
      expect(Issue.exists?(issue.id)).to be(false)
      expect(Issue.exists?(blocker.id)).to be(true)
      expect(Rails.logger).not_to have_received(:warn)
    end

    it "replaces the link rows of Related and Duplicate targets" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:)
      related = create(:issue, user:, project:)
      duplicate = create(:issue, user:, project:)
      create(:issues_link, source_issue: issue, target_issue: related,
        link_type: :related)
      create(:issues_link, source_issue: issue, target_issue: duplicate,
        link_type: :duplicate)

      delete_with_broadcast(issue)

      updates = live_updates(user)
      expect(updates.map { it["action"] })
        .to eq(%w[remove replace replace])
      expect(updates.map { it["target"] }.last(2)).to contain_exactly(
        link_rows_target(related), link_rows_target(duplicate)
      )
      expect(Issue.exists?(issue.id)).to be(false)
    end

    it "re-places the Cards that a closed Issue blocked" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:, status: :done)
      blocked = create(:issue, user:, project:)
      create(:issues_link, source_issue: issue, target_issue: blocked)

      delete_with_broadcast(issue)

      expect(card_messages(user).map { it["action"] })
        .to eq(%w[remove place_card])
    end

    it "passes on an error from the block and sends nothing" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:)
      blocked = create(:issue, user:, project:)
      create(:issues_link, source_issue: issue, target_issue: blocked)

      expect {
        described_class.issue_deleted(issue) { raise("db down") }
      }.to raise_error("db down")

      expect(Issue.exists?(issue.id)).to be(true)
      expect(live_updates(user)).to be_empty
    end

    it "deletes the Issue and logs a warning when a message fails" do
      user = create(:user)
      issue = create(:issue, user:)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      expect { delete_with_broadcast(issue) }.not_to raise_error

      expect(Issue.exists?(issue.id)).to be(false)
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{issue.id} broadcast failed: cable down")
    end

    it "deletes the Issue and logs a warning when the read fails" do
      user = create(:user)
      issue = create(:issue, user:)
      allow(Issues::Link).to receive(:link_type_blocks)
        .and_raise(RuntimeError, "read failed")
      allow(Rails.logger).to receive(:warn)

      expect { delete_with_broadcast(issue) }.not_to raise_error

      expect(Issue.exists?(issue.id)).to be(false)
      expect(live_updates(user).map { it["action"] }).to eq(["remove"])
      expect(Rails.logger).to have_received(:warn).once
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{issue.id} broadcast failed: read failed")
    end

    it "deletes the Issue and logs a warning when the owner read fails" do
      user = create(:user)
      issue = create(:issue, user:)
      allow(issue).to receive(:user).and_raise(RuntimeError, "owner failed")
      allow(Rails.logger).to receive(:warn)

      expect { delete_with_broadcast(issue) }.not_to raise_error

      expect(Issue.exists?(issue.id)).to be(false)
      expect(Rails.logger).to have_received(:warn).once
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{issue.id} broadcast failed: owner failed")
    end
  end

  describe "row messages" do
    def row_actions(user)
      actions(user).select do
        it.last.start_with?("sub_issues_container_", "link_rows_")
      end
    end

    def sub_issues_target(issue)
      Issues::SubIssuesComponent.container_id(issue)
    end

    it "updates the Sub-issues of the Parent and nothing else" do
      user = create(:user)
      other = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:, title: "Old")
      sibling = create(:issue, user:, project:, parent:, title: "Sibling")
      bystander = create(:issue, user:, project:)
      create(:issue, user: other)
      child.update!(title: "<b>&New", status: :done)

      described_class.issue_changed(child)

      update = sub_issues_updates(user, parent).sole
      expect(update["method"]).to be_nil
      expect(update.card).to have_css(
        "section##{Issues::SubIssuesComponent.target_id(parent)}",
        text: "1 of 2 closed"
      )
      expect(update.card).to have_css("li", text: "<b>&New")
      expect(update.card).to have_css("li", text: "Sibling")
      expect(update.card).to have_no_css("b")
      expect(row_actions(user)).to eq(
        [["update", sub_issues_target(parent)]]
      )
      expect(sub_issues_updates(user, sibling)).to be_empty
      expect(sub_issues_updates(user, bystander)).to be_empty
      expect(live_updates(other)).to be_empty
    end

    it "sends the row messages after the page messages" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:)
      linked = create(:issue, user:, project:)
      create(:issues_link, :related, source_issue: child,
        target_issue: linked)

      described_class.issue_changed(child)

      expect(actions(user).last(2)).to eq(
        [
          ["update", sub_issues_target(parent)],
          ["replace", link_rows_target(linked)]
        ]
      )
      expect(actions(user).first(4).map(&:first))
        .to eq(%w[place_card replace replace update])
    end

    it "empties the container when the last Sub-issue leaves" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:)
      child.update!(parent: nil)

      described_class.issue_changed(child)

      update = sub_issues_updates(user, parent).sole
      expect(update.card).to have_no_css("section")
      expect(update.card).to have_no_css("li")
    end

    it "updates the old and the new Parent when the Parent changes" do
      user = create(:user)
      project = create(:issues_project, user:)
      old_parent = create(:issue, user:, project:)
      new_parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent: old_parent)
      child.update!(parent: new_parent)

      described_class.issue_changed(child)

      expect(sub_issues_updates(user, old_parent).sole.card)
        .to have_no_css("li")
      expect(sub_issues_updates(user, new_parent).sole.card)
        .to have_css("li##{"sub_issue_row_issue_#{child.id}"}")
    end

    it "sends one Sub-issues update when the Parent did not change" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:)

      described_class.issue_changed(child)

      expect(sub_issues_updates(user, parent).size).to eq(1)
      expect(link_rows_updates(user, parent)).to be_empty
    end

    it "sends no row message for an Issue with no Parent and no link" do
      issue = create(:issue)

      described_class.issue_changed(issue)

      expect(live_updates(issue.user).size).to eq(4)
      expect(row_actions(issue.user)).to be_empty
    end

    it "replaces the link rows of each linked Issue, of every type" do
      user = create(:user)
      other = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:, title: "<b>&Changed")
      blocked = create(:issue, user:, project:)
      blocker = create(:issue, user:, project:)
      related = create(:issue, user:, project:)
      duplicate = create(:issue, user:, project:)
      unrelated = create(:issue, user:, project:)
      create(:issue, user: other)
      create(:issues_link, source_issue: issue, target_issue: blocked)
      create(:issues_link, source_issue: blocker, target_issue: issue)
      create(:issues_link, :related, source_issue: related,
        target_issue: issue)
      create(:issues_link, :duplicate, source_issue: issue,
        target_issue: duplicate)
      issue.update!(status: :in_review)

      described_class.issue_changed(issue)

      [blocked, blocker, related, duplicate].each do |linked|
        update = link_rows_updates(user, linked).sole
        expect(update.card).to have_css("li a", text: "<b>&Changed")
        expect(update.card).to have_css("li", text: "In Review")
        expect(update.card).to have_no_css("b")
      end
      expect(link_rows_updates(user, unrelated)).to be_empty
      expect(link_rows_updates(user, issue)).to be_empty
      expect(live_updates(other)).to be_empty
    end

    it "sends one link-rows replace for an Issue joined twice" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:)
      linked = create(:issue, user:, project:)
      create(:issues_link, source_issue: issue, target_issue: linked)
      create(:issues_link, :related, source_issue: linked,
        target_issue: issue)

      described_class.issue_changed(issue)

      update = link_rows_updates(user, linked).sole
      expect(update.card).to have_css("li", count: 2)
    end

    it "skips a Parent that is gone and still updates the linked Issues" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:)
      linked = create(:issue, user:, project:)
      create(:issues_link, :related, source_issue: child,
        target_issue: linked)
      child.update!(parent: nil)
      parent.delete

      described_class.issue_changed(child)

      expect(sub_issues_updates(user, parent)).to be_empty
      expect(link_rows_updates(user, linked).size).to eq(1)
    end

    it "keeps the page messages when the row render raises" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:)
      allow(Issues::SubIssuesComponent).to receive(:new)
        .and_raise(RuntimeError, "render failed")
      allow(Rails.logger).to receive(:warn)

      expect { described_class.issue_changed(child) }.not_to raise_error

      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{child.id} broadcast failed: render failed")
      expect(live_updates(user).map { it["action"] })
        .to eq(%w[place_card replace replace update update_card])
    end

    it "locks one Issue at a time for each row message" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:)
      linked = create(:issue, user:, project:)
      create(:issues_link, :related, source_issue: child,
        target_issue: linked)
      statements = []
      subscriber = ActiveSupport::Notifications
        .subscribe("sql.active_record") { statements << it.payload[:sql] }
      allow(Turbo::StreamsChannel).to receive(:broadcast_action_to)
        .and_wrap_original do |original, *args, **options|
          statements << "BROADCAST #{options[:target]}"
          original.call(*args, **options)
        end

      described_class.issue_changed(child)

      ActiveSupport::Notifications.unsubscribe(subscriber)
      rows = statements.drop_while do
        !it.start_with?("BROADCAST #{sub_issues_target(parent)}") &&
          !it.start_with?("BROADCAST #{link_rows_target(linked)}")
      end
      first_release = statements.rindex { it.start_with?("RELEASE SAVEPOINT") }
      locks = statements.each_index.select do
        statements[it].match?(/FROM "issues".*FOR UPDATE/)
      end
      savepoints = statements.each_index.select do
        statements[it].start_with?("SAVEPOINT")
      end
      releases = statements.each_index.select do
        statements[it].start_with?("RELEASE SAVEPOINT")
      end
      expect(rows.size).to be >= 2
      expect(first_release).to be_present
      expect(locks.size).to eq(3)
      expect(savepoints.size).to eq(3)
      expect(releases.size).to eq(3)
      expect(releases.first).to be < savepoints[1]
      expect(releases[1]).to be < savepoints[2]
      expect(statements.index("BROADCAST #{sub_issues_target(parent)}"))
        .to be_between(locks[1], releases[1])
      expect(statements.index("BROADCAST #{link_rows_target(linked)}"))
        .to be_between(locks[2], releases[2])
    end

    it "shows both new values on the shared Parent after two changes" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      first = create(:issue, user:, project:, parent:)
      second = create(:issue, user:, project:, parent:)
      first.update!(status: :done)
      second.update!(status: :done)

      described_class.issue_changed(first)
      described_class.issue_changed(second)

      last = sub_issues_updates(user, parent).last
      expect(last.card).to have_css("section", text: "2 of 2 closed")
    end

    it "shows both new titles on the shared Issue after two changes" do
      user = create(:user)
      project = create(:issues_project, user:)
      shared = create(:issue, user:, project:)
      first = create(:issue, user:, project:, title: "First")
      second = create(:issue, user:, project:, title: "Second")
      create(:issues_link, :related, source_issue: first,
        target_issue: shared)
      create(:issues_link, :related, source_issue: second,
        target_issue: shared)
      first.update!(title: "First new")
      second.update!(title: "Second new")

      described_class.issue_changed(first)
      described_class.issue_changed(second)

      last = link_rows_updates(user, shared).last
      expect(last.card).to have_css("li", text: "First new")
      expect(last.card).to have_css("li", text: "Second new")
    end

    it "replaces the link rows of both Issues for link_changed" do
      user = create(:user)
      other = create(:user)
      project = create(:issues_project, user:)
      source = create(:issue, user:, project:)
      target = create(:issue, user:, project:, title: "Target")
      bystander = create(:issue, user:, project:)
      create(:issue, user: other)
      create(:issues_link, :related, source_issue: source,
        target_issue: target)

      described_class.link_changed(source, target)

      expect(actions(user)).to eq(
        [
          ["place_card", Issues::BoardComponent.column_id(
            project, source.status
          )],
          ["place_card", Issues::BoardComponent.column_id(
            project, target.status
          )],
          ["replace", link_rows_target(source)],
          ["replace", link_rows_target(target)]
        ]
      )
      expect(link_rows_updates(user, source).sole.card)
        .to have_css("h3", text: "Related")
      expect(link_rows_updates(user, target).sole.card)
        .to have_css("li", text: source.identifier)
      expect(link_rows_updates(user, bystander)).to be_empty
      expect(live_updates(other)).to be_empty
    end

    it "sends the link rows after the Timeline appends of link_changed" do
      user = create(:user)
      project = create(:issues_project, user:)
      source = create(:issue, user:, project:)
      target = create(:issue, user:, project:)
      link = create(:issues_link, :related, source_issue: source,
        target_issue: target)
      entry = create(:issues_activity_entry, issue: source)

      described_class.link_changed(source, target, entries: [entry])

      expect(live_updates(user).map { it["action"] })
        .to eq(%w[place_card place_card append replace replace])
      expect(link).to be_persisted
    end

    it "keeps the Card messages when the link-rows render raises" do
      user = create(:user)
      source = create(:issue, user:)
      target = create(:issue, user:)
      allow(Issues::LinkRowsComponent).to receive(:new)
        .and_raise(RuntimeError, "render failed")
      allow(Rails.logger).to receive(:warn)

      expect { described_class.link_changed(source, target) }
        .not_to raise_error

      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{source.id} broadcast failed: render failed")
      expect(live_updates(user).map { it["action"] })
        .to eq(%w[place_card place_card])
    end

    it "updates the Parent and each linked Issue when an Issue is deleted" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      issue = create(:issue, user:, project:, parent:)
      related = create(:issue, user:, project:)
      blocker = create(:issue, user:, project:)
      bystander = create(:issue, user:, project:)
      create(:issues_link, :related, source_issue: issue,
        target_issue: related)
      create(:issues_link, source_issue: blocker, target_issue: issue)

      described_class.issue_deleted(issue) { issue.destroy! }

      expect(Issue.exists?(issue.id)).to be(false)
      expect(sub_issues_updates(user, parent).sole.card)
        .to have_no_css("li")
      expect(link_rows_updates(user, related).sole.card)
        .to have_no_css("li")
      expect(link_rows_updates(user, blocker).sole.card)
        .to have_no_css("li")
      expect(link_rows_updates(user, bystander)).to be_empty
    end

    it "deletes the Issue and warns when the row render raises" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      issue = create(:issue, user:, project:, parent:)
      allow(Issues::SubIssuesComponent).to receive(:new)
        .and_raise(RuntimeError, "render failed")
      allow(Rails.logger).to receive(:warn)

      expect do
        described_class.issue_deleted(issue) { issue.destroy! }
      end.not_to raise_error

      expect(Issue.exists?(issue.id)).to be(false)
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{issue.id} broadcast failed: render failed")
    end

    it "deletes the Issue and updates the Parent when the link read raises" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      issue = create(:issue, user:, project:, parent:)
      allow(Issues::Link).to receive(:touching)
        .and_raise(RuntimeError, "read failed")
      allow(Rails.logger).to receive(:warn)

      described_class.issue_deleted(issue) { issue.destroy! }

      expect(Issue.exists?(issue.id)).to be(false)
      expect(sub_issues_updates(user, parent).size).to eq(1)
      expect(Rails.logger).to have_received(:warn).once
        .with("Issue #{issue.id} broadcast failed: read failed")
    end

    it "reads the linked Issues before the delete runs" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:)
      related = create(:issue, user:, project:)
      create(:issues_link, :related, source_issue: issue,
        target_issue: related)

      described_class.issue_deleted(issue) { issue.destroy! }

      expect(Issues::Link.where(target_issue_id: related.id)).to be_empty
      expect(link_rows_updates(user, related).size).to eq(1)
    end
  end
end

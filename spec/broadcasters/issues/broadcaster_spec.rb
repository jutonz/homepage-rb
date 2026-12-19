require "rails_helper"

RSpec.describe Issues::Broadcaster do
  def stream_for(issue) = card_update(issue.user)

  def actions(user) = live_updates(user).map { [it["action"], it["target"]] }

  def card_actions(user)
    actions(user).select { it.first.in?(%w[place_card update_blockers]) }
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

      panel = page_updates(user).last.card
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
      expect(stream["panel"]).to eq(panel_id)
      expect(stream.card).to have_css("##{card_id(issue)}")
      expect(stream.card).to have_css(
        "##{panel_id}", text: "Holder", visible: :all
      )
    end

    it "sends the panel id and no panel for an Issue with no blocker" do
      user = create(:user)
      issue = create(:issue, user:)

      described_class.issue_changed(issue)

      stream = stream_for(issue)
      expect(stream["panel"])
        .to eq(Issues::BlockersPanelComponent.panel_id(issue))
      expect(stream.card).to have_css("##{card_id(issue)}")
      expect(stream.card).to have_no_css(
        "[data-role=blockers-panel]", visible: :all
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
        ["update_blockers", card_id(first)],
        ["update_blockers", card_id(second)]
      )
      expect(live_updates(user).first["action"]).to eq("place_card")
      expect(actions(user)).not_to include(
        ["update_blockers", card_id(bystander)]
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

      update = live_updates(user).find { it["action"] == "update_blockers" }
      panel_id = Issues::BlockersPanelComponent.panel_id(waits)
      expect(update["target"]).to eq(card_id(waits))
      expect(update["board"]).to eq(Issues::BoardComponent.target_id(project))
      expect(update["panel"]).to eq(panel_id)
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

      update = live_updates(user).find { it["action"] == "update_blockers" }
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

      update = live_updates(user).find { it["action"] == "update_blockers" }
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

      expect(blockers_update(user, waits).card).to have_css(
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

      update = live_updates(user).find { it["action"] == "update_blockers" }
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

  describe "row locks" do
    it "locks each changed Issue in its own transaction for link_changed" do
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
      expect(locks.size).to eq(2)
      expect(savepoints.size).to eq(2)
      expect(releases.size).to eq(2)
      expect(savepoints.first).to be < locks.first
      expect(releases.first).to be < savepoints.last
      expect(savepoints.last).to be < locks.last
      expect(locks.last).to be < releases.last
      reads = statements.each_index.select do
        statements[it].match?(/FROM "issues".*JOIN "?issues_links"?/)
      end
      first_read = reads.find { it > savepoints.first }
      last_read = reads.find { it > savepoints.last }
      expect(locks.first).to be < first_read
      expect(first_read).to be < releases.first
      expect(locks.last).to be < last_read
      expect(last_read).to be < releases.last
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
      expect(actions(user).map(&:first))
        .to eq(%w[place_card place_card update_blockers])
      expect(actions(user)).to contain_exactly(
        ["place_card", ready],
        ["place_card", ready],
        ["update_blockers", card_id(downstream)]
      )
      expect(actions(user)).not_to include(
        ["update_blockers", card_id(waits)],
        ["update_blockers", card_id(bystander)]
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

      expect(actions(user).count(["update_blockers", card_id(waits)]))
        .to eq(1)
      expect(actions(user).map(&:first).count("place_card")).to eq(2)
    end

    it "does not send an update for an Issue that the link changed" do
      user = create(:user)
      project = create(:issues_project, user:)
      blocker = create(:issue, user:, project:)
      waits = create(:issue, user:, project:)
      block(blocker, waits)

      described_class.link_changed(blocker, waits)

      expect(actions(user).map(&:first)).to eq(%w[place_card place_card])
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

      expect(actions(user).map(&:first)).to eq(%w[place_card place_card])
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

      expect(actions(user).map(&:first)).to eq(%w[place_card place_card])
      expect(placed_update(user, b).card)
        .to have_no_css("[data-role=blocked-indicator]", visible: :all)
    end

    it "places a Card once when both arguments name the same Issue" do
      user = create(:user)
      issue = create(:issue, user:)

      described_class.link_changed(issue, issue)

      expect(actions(user).map(&:first)).to eq(%w[place_card])
    end

    it "sends to the stream of the owner only" do
      user = create(:user)
      other_user = create(:user)
      a = create(:issue, user:)
      b = create(:issue, user:)

      described_class.link_changed(a, b)

      expect(live_updates(user).size).to eq(2)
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
      statements = []
      subscriber = ActiveSupport::Notifications
        .subscribe("sql.active_record") { statements << it.payload[:sql] }
      allow(Turbo::StreamsChannel).to receive(:broadcast_append_to) do
        statements << "APPEND"
      end

      described_class.comment_added(comment)

      ActiveSupport::Notifications.unsubscribe(subscriber)
      lock = statements.index { it.match?(/FROM "issues".*FOR UPDATE/) }
      release = statements.index { it.start_with?("RELEASE SAVEPOINT") }
      append = statements.index("APPEND")
      expect(lock).to be < append
      expect(append).to be < release
    end

    it "logs a warning that names the Issue and does not raise" do
      comment = create(:issues_comment)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      expect { described_class.comment_added(comment) }.not_to raise_error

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
      expect(savepoints.size).to eq(2)
      expect(locks.size).to eq(2)
      expect(releases.size).to eq(2)
      savepoints.zip(locks, releases).each do |savepoint, lock, release|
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
          "##{Issues::BlockersPanelComponent.panel_id(issue)}"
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

      updates = live_updates(user)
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

      card = live_updates(user).last.card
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

      updates = live_updates(user)
      expect(updates.map { it["action"] }).to eq(["remove"])
      expect(updates.sole.raw).not_to include(card_id(elsewhere))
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

    it "removes a blocked Issue's Card and list and leaves its blocker" do
      user = create(:user)
      project = create(:issues_project, user:)
      blocker = create(:issue, user:, project:)
      issue = create(:issue, user:, project:)
      create(:issues_link, source_issue: blocker, target_issue: issue)
      allow(Rails.logger).to receive(:warn)

      delete_with_broadcast(issue)

      update = live_updates(user).sole
      expect(update["action"]).to eq("remove")
      expect(update["targets"]).to eq(
        "##{card_id(issue)}, " \
          "##{Issues::BlockersPanelComponent.panel_id(issue)}"
      )
      expect(Issue.exists?(issue.id)).to be(false)
      expect(Issue.exists?(blocker.id)).to be(true)
      expect(Rails.logger).not_to have_received(:warn)
    end

    it "sends nothing for Related and Duplicate targets" do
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
      expect(updates.map { it["action"] }).to eq(["remove"])
      expect(Issue.exists?(issue.id)).to be(false)
    end

    it "re-places the Cards that a closed Issue blocked" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:, status: :done)
      blocked = create(:issue, user:, project:)
      create(:issues_link, source_issue: issue, target_issue: blocked)

      delete_with_broadcast(issue)

      expect(live_updates(user).map { it["action"] })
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
end

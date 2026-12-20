module LiveUpdates
  ALL_ACTIONS = %w[place_card replace replace update].freeze

  class Update
    attr_reader :raw, :card

    def initialize(payload)
      @raw = JSON.parse(payload)
      @stream = Capybara.string(raw).find("turbo-stream")
      @card = Capybara.string(raw[%r{<template>(.*)</template>}m, 1])
    end

    def [](name) = @stream[name]
  end

  def live_updates(user)
    ActionCable.server.pubsub.broadcasts(user.issues_stream_name).map do
      Update.new(it)
    end
  end

  def card_update(user)
    live_updates(user).select { it["action"] == "place_card" }.sole
  end

  def page_updates(user)
    live_updates(user).reject do
      %w[place_card update_card append].include?(it["action"])
    end
  end

  def header_update(user, issue)
    replace_update(user, Issues::HeaderTitleComponent.target_id(issue))
  end

  def description_update(user, issue)
    replace_update(user, Issues::DescriptionComponent.target_id(issue))
  end

  def comment_updates(user, comment)
    target = Issues::CommentComponent.item_id(comment)
    live_updates(user).select do
      it["action"] == "replace" && it["target"] == target
    end
  end

  def replace_update(user, target)
    live_updates(user).find do
      it["action"] == "replace" && it["target"] == target
    end
  end

  def panel_update(user)
    live_updates(user).select do
      it["action"] == "update" &&
        it["target"].start_with?("properties_issue_")
    end.last
  end

  def sub_issues_updates(user, parent)
    target = Issues::SubIssuesComponent.container_id(parent)
    live_updates(user).select do
      it["action"] == "update" && it["target"] == target
    end
  end

  def link_rows_updates(user, issue)
    target = Issues::LinkRowsComponent.target_id(issue)
    live_updates(user).select do
      it["action"] == "replace" && it["target"] == target
    end
  end

  def update_cards(user)
    live_updates(user).select { it["action"] == "update_card" }
  end

  def timeline_appends(user)
    live_updates(user).select { it["action"] == "append" }
  end

  def timeline_removals(user)
    live_updates(user).select { it["action"] == "remove" }
  end

  def live_update_actions(user)
    live_updates(user).map { it["action"] }
  end

  class Statements
    def initialize(statements) = @statements = statements

    def lock = index(/FROM "issues".*FOR UPDATE/)

    def release = index(/\ARELEASE SAVEPOINT/)

    def broadcast = index("BROADCAST")

    def query(pattern) = index(pattern)

    private

    def index(marker)
      @statements.index do
        marker.is_a?(Regexp) ? it.match?(marker) : it == marker
      end
    end
  end

  def capture_statements(broadcast_method)
    statements = []
    subscriber = ActiveSupport::Notifications
      .subscribe("sql.active_record") { statements << it.payload[:sql] }
    allow(Turbo::StreamsChannel).to receive(broadcast_method) do
      statements << "BROADCAST"
    end
    yield
    Statements.new(statements)
  ensure
    ActiveSupport::Notifications.unsubscribe(subscriber)
  end

  def have_panel_status(text)
    have_css("button[aria-label='Change status']", text:)
  end

  def have_panel_label(text)
    have_css("#issue_labels li", text:)
  end

  def updated_card(user, issue)
    target = Issues::IssueCardComponent.target_id(issue)
    live_updates(user).find do
      it["action"] == "update_card" && it["target"] == target
    end
  end

  def placed_update(user, issue)
    id = Issues::IssueCardComponent.target_id(issue)
    live_updates(user).find do
      it["action"] == "place_card" && it.card.has_css?("##{id}")
    end
  end

  def drop_cable(user)
    ActionCable.server.remote_connections.where(current_user: user)
      .disconnect(reconnect: true)
    expect(page).to have_no_css("turbo-cable-stream-source[connected]")
  end

  # ActionCable reopens a dropped socket only from its ConnectionMonitor
  # poll, which waits 6 to 12 seconds.
  def reopen_cable
    page.execute_script(<<~JS)
      import("@hotwired/turbo-rails").then(async ({cable}) => {
        (await cable.getConsumer()).connection.reopen()
      })
    JS
  end

  def raise_on_broadcast
    allow(Turbo::StreamsChannel).to receive(:broadcast_action_to)
      .and_raise(RuntimeError, "cable down")
  end
end

# typed: strict

module Issues
  class Broadcaster
    sig { params(issue: Issue).void }
    def self.issue_changed(issue)
      # The row lock makes concurrent saves to one Issue send their messages
      # one after the other. Without it the messages interleave, and the page
      # can end on the older values.
      Issue.transaction do
        broadcaster = new(issue.id)
        broadcaster.place_card
        broadcaster.issue_page
      end
    rescue => e
      Rails.logger.warn("Issue #{issue.id} broadcast failed: #{e.message}")
    end

    sig { params(issue_id: Integer).void }
    def initialize(issue_id)
      @issue = T.let(Issue.lock.find(issue_id), Issue)
    end

    sig { void }
    def place_card
      project = T.must(@issue.project)
      Turbo::StreamsChannel.broadcast_action_to(
        T.must(@issue.user).issues_stream_name,
        action: :place_card,
        target: Issues::BoardComponent.column_id(project, @issue.status),
        attributes: {
          "board" => Issues::BoardComponent.target_id(project),
          "previous-card" => previous_card_id
        },
        renderable: Issues::IssueCardComponent.new(
          issue: @issue, blockers: blockers
        ),
        layout: false
      )
    end

    sig { void }
    def issue_page
      stream = T.must(@issue.user).issues_stream_name
      Turbo::StreamsChannel.broadcast_replace_to(
        stream,
        target: Issues::HeaderTitleComponent.target_id(@issue),
        renderable: Issues::HeaderTitleComponent.new(issue: @issue),
        layout: false
      )
      Turbo::StreamsChannel.broadcast_replace_to(
        stream,
        target: Issues::DescriptionComponent.target_id(@issue),
        renderable: Issues::DescriptionComponent.new(issue: @issue),
        layout: false
      )
      Turbo::StreamsChannel.broadcast_action_to(
        stream,
        action: :update,
        target: Issues::PropertiesPanelComponent.container_id(@issue),
        attributes: {method: :morph},
        renderable: Issues::PropertiesPanelComponent.new(issue: @issue),
        layout: false
      )
    end

    private

    sig { returns(T::Array[Issue]) }
    def blockers
      Issues::OpenBlockersQuery.call(issues: [@issue]).fetch(@issue.id, [])
    end

    sig { returns(T.nilable(String)) }
    def previous_card_id
      previous = Issue
        .where(project_id: @issue.project_id, status: @issue.status)
        .where(position: ...@issue.position)
        .order(position: :desc)
        .first
      previous && Issues::IssueCardComponent.target_id(previous)
    end
  end
end

# typed: strict

module Issues
  class Broadcaster
    sig { params(issue: Issue).void }
    def self.issue_changed(issue)
      # The row lock makes concurrent saves to one Issue send their messages
      # one after the other. Without it the messages interleave, and the page
      # can end on the older values.
      warn_on_failure(issue) do
        Issue.transaction do
          broadcaster = new(issue.id)
          broadcaster.place_card
          broadcaster.issue_page
        end
      end
    end

    sig { params(issue: Issue, block: T.proc.void).void }
    def self.issue_deleted(issue, &block)
      blocked_ids = warn_on_failure(issue) { blocked_issue_ids(issue) } || []
      block.call
      warn_on_failure(issue) do
        remove_card(issue, T.must(issue.user).issues_stream_name)
        blocked_ids.each do # mutineer:disable-line collection_method -- unused
          new(it).place_card
        end
      end
    end

    sig { params(issue: Issue).returns(T::Array[Integer]) }
    def self.blocked_issue_ids(issue)
      Issues::Link.link_type_blocks
        .where(source_issue_id: issue.id)
        .joins(:target_issue)
        .where(issues: {project_id: issue.project_id})
        .pluck(:target_issue_id)
    end
    private_class_method :blocked_issue_ids

    sig { params(issue: Issue, stream: String).void }
    def self.remove_card(issue, stream)
      Turbo::StreamsChannel.broadcast_remove_to(
        stream,
        targets: [
          Issues::IssueCardComponent.target_id(issue),
          Issues::BlockersPanelComponent.panel_id(issue)
        ].map { "##{it}" }.join(", ")
      )
    end
    private_class_method :remove_card

    sig do
      type_parameters(:R)
        .params(issue: Issue, blk: T.proc.returns(T.type_parameter(:R)))
        .returns(T.nilable(T.type_parameter(:R)))
    end
    def self.warn_on_failure(issue, &blk)
      blk.call
    rescue => e
      Rails.logger.warn("Issue #{issue.id} broadcast failed: #{e.message}")
      nil
    end
    private_class_method :warn_on_failure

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

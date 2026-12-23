# typed: strict

module Issues
  class Broadcaster
    sig do
      params(issue: Issue, entries: T::Array[Issues::ActivityEntry]).void
    end
    def self.issue_changed(issue, entries: [])
      parent_ids = [issue.parent_id, issue.parent_id_before_last_save]
      # The row lock makes concurrent saves to one Issue send their messages
      # one after the other. Without it the messages interleave, and the page
      # can end on the older values.
      warn_on_failure(issue) do
        Issue.transaction do
          Issue.lock.find(issue.id)
          new([issue.id], parent_ids:).broadcast_issue
          palette_parent_action(issue) if parent_reassigned?(issue)
          entries.each do # mutineer:disable-line collection_method -- map sends
            append_to_timeline(it)
          end
        end
        related_rows(parent_ids:, linked_ids: linked_issue_ids(issue))
      end
    end

    sig { params(issue: Issue).returns(T::Boolean) }
    def self.parent_reassigned?(issue)
      issue.saved_change_to_parent_id? && !issue.previously_new_record?
    end

    sig { params(issue: Issue).void }
    def self.palette_parent_action(issue)
      stream = T.must(issue.user).issues_stream_name
      Turbo::StreamsChannel.broadcast_replace_to(
        stream,
        target: Issues::PaletteParentActionComponent.target_id(issue),
        renderable: Issues::PaletteParentActionComponent.new(issue:),
        layout: false
      )
      Turbo::StreamsChannel.broadcast_update_to(
        stream,
        target: Issues::PaletteParentActionComponent.chip_id(issue),
        content: Issues::PaletteParentActionComponent.label_for(issue)
      )
    end

    sig do
      params(
        parent_ids: T::Array[T.nilable(Integer)],
        linked_ids: T::Array[Integer]
      ).void
    end
    def self.related_rows(parent_ids:, linked_ids:)
      # Hold one row lock at a time. Two writers that change a Sub-issue and
      # its Parent, or two linked Issues, each hold one Issue and want the
      # other, so nested locks would deadlock.
      parent_ids.compact.uniq.each do |id|
        locked_issue(id) do |parent|
          Turbo::StreamsChannel.broadcast_update_to(
            T.must(parent.user).issues_stream_name,
            target: Issues::SubIssuesComponent.container_id(parent),
            renderable: Issues::SubIssuesComponent.new(issue: parent),
            layout: false
          )
        end
      end
      unique_ids = linked_ids.uniq
      unique_ids.each do # mutineer:disable-line collection_method -- map sends
        locked_issue(it) do |linked|
          Turbo::StreamsChannel.broadcast_replace_to(
            T.must(linked.user).issues_stream_name,
            target: Issues::LinkRowsComponent.target_id(linked),
            renderable: Issues::LinkRowsComponent.new(issue: linked),
            layout: false
          )
        end
      end
    end
    private_class_method :related_rows

    sig do
      params(id: Integer, blk: T.proc.params(issue: Issue).void).void
    end
    def self.locked_issue(id, &blk)
      Issue.transaction do
        issue = Issue.lock.find_by(id:)
        blk.call(issue) if issue
      end
    end
    private_class_method :locked_issue

    sig { params(issue: Issue).returns(T::Array[Integer]) }
    def self.linked_issue_ids(issue)
      Issues::Link.touching(issue)
        .pluck(:source_issue_id, :target_issue_id)
        .flatten - [issue.id]
    end
    private_class_method :linked_issue_ids

    sig { params(comment: Issues::Comment).void }
    def self.comment_added(comment)
      issue = T.must(comment.issue)
      warn_on_failure(issue) do
        Issue.transaction do
          Issue.lock.find(issue.id)
          next unless Issues::Comment.exists?(comment.id)

          append_to_timeline(comment)
        end
      end
    end

    sig { params(comment: Issues::Comment).void }
    def self.comment_edited(comment)
      return unless comment.saved_changes?

      issue = T.must(comment.issue)
      warn_on_failure(issue) do
        Issue.transaction do
          Issue.lock.find(issue.id)
          Turbo::StreamsChannel.broadcast_replace_to(
            T.must(issue.user).issues_stream_name,
            target: Issues::CommentComponent.item_id(comment),
            attributes: {method: :morph},
            renderable: Issues::CommentComponent.new(comment:),
            layout: false
          )
        end
      end
    end

    sig { params(comment: Issues::Comment).void }
    def self.comment_deleted(comment)
      issue = T.must(comment.issue)
      warn_on_failure(issue) do
        Issue.transaction do
          Issue.lock.find(issue.id)
          Turbo::StreamsChannel.broadcast_remove_to(
            T.must(issue.user).issues_stream_name,
            target: Issues::CommentComponent.item_id(comment)
          )
        end
      end
    end

    sig do
      params(item: T.any(Issues::Comment, Issues::ActivityEntry)).void
    end
    def self.append_to_timeline(item)
      issue = T.must(item.issue)
      Turbo::StreamsChannel.broadcast_append_to(
        T.must(issue.user).issues_stream_name,
        target: Issues::TimelineComponent.list_id(issue),
        renderable: timeline_item(item),
        layout: false
      )
    end
    private_class_method :append_to_timeline

    sig do
      params(item: T.any(Issues::Comment, Issues::ActivityEntry))
        .returns(ApplicationComponent)
    end
    def self.timeline_item(item)
      case item
      when Issues::Comment then Issues::CommentComponent.new(comment: item)
      else Issues::ActivityEntryComponent.new(entry: item)
      end
    end
    private_class_method :timeline_item

    sig { params(issue: Issue, block: T.proc.void).void }
    def self.issue_deleted(issue, &block)
      blocked_ids = warn_on_failure(issue) { blocked_issue_ids(issue) } || []
      parent_ids = [issue.parent_id].compact
      linked_ids = warn_on_failure(issue) { linked_issue_ids(issue) } || []
      block.call
      warn_on_failure(issue) do
        remove_card(issue, T.must(issue.user).issues_stream_name)
        if blocked_ids.any? || parent_ids.any?
          new(blocked_ids, parent_ids:).broadcast_removal
        end
        related_rows(parent_ids:, linked_ids:)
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
          Issues::BlockersPanelComponent.panel_id(issue),
          Issues::SubIssuesPanelComponent.panel_id(issue)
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

    sig do
      params(
        issue: Issue,
        other_issue: Issue,
        entries: T::Array[Issues::ActivityEntry]
      ).void
    end
    def self.link_changed(issue, other_issue, entries: [])
      new([issue.id, other_issue.id]).broadcast_link
      entries.each do # mutineer:disable-line collection_method -- map sends
        append_to_timeline(it)
      end
      related_rows(
        parent_ids: [],
        linked_ids: [issue.id, other_issue.id]
      )
    rescue => e
      Rails.logger.warn("Issue #{issue.id} broadcast failed: #{e.message}")
    end

    sig do
      params(
        changed_ids: T::Array[Integer],
        parent_ids: T::Array[T.nilable(Integer)]
      ).void
    end
    def initialize(changed_ids, parent_ids: [])
      @changed = T.let(
        changed_ids.uniq.map { Issue.find(it) },
        T::Array[Issue]
      )
      @affected = T.let(load_affected, T::Array[Issue])
      @parents = T.let(load_parents(parent_ids), T::Array[Issue])
      @blockers = T.let(
        Issues::OpenBlockersQuery.call(issues: @affected + @parents),
        T::Hash[Integer, T::Array[Issue]]
      )
      @sub_issues = T.let(
        Issues::SubIssuesQuery.call(issues: @changed + @affected + @parents),
        T::Hash[Integer, T::Array[Issue]]
      )
    end

    sig { void }
    def broadcast_issue
      read_blockers(@changed)
      @changed.each { place_card(it) }
      @changed.each { issue_page(it) }
      update_affected
      update_parents
    end

    sig { void }
    def broadcast_removal
      place_changed_cards
      update_parents
    end

    sig { void }
    def broadcast_link
      place_changed_cards
      update_affected
    end

    sig { void }
    def place_changed_cards
      ids = @changed.map(&:id)
      ids.each do |id| # mutineer:disable-line collection_method -- map sends
        Issue.transaction do
          issue = Issue.lock.find(id)
          read_blockers([issue])
          place_card(issue)
        end
      end
    end

    sig { params(issue: Issue).void }
    def issue_page(issue)
      stream = T.must(issue.user).issues_stream_name
      Turbo::StreamsChannel.broadcast_replace_to(
        stream,
        target: Issues::HeaderTitleComponent.target_id(issue),
        renderable: Issues::HeaderTitleComponent.new(issue: issue),
        layout: false
      )
      Turbo::StreamsChannel.broadcast_replace_to(
        stream,
        target: Issues::DescriptionComponent.target_id(issue),
        renderable: Issues::DescriptionComponent.new(issue: issue),
        layout: false
      )
      Turbo::StreamsChannel.broadcast_action_to(
        stream,
        action: :update,
        target: Issues::PropertiesPanelComponent.container_id(issue),
        attributes: {method: :morph},
        renderable: Issues::PropertiesPanelComponent.new(issue: issue),
        layout: false
      )
    end

    private

    sig { params(issues: T::Array[Issue]).void }
    def read_blockers(issues)
      @blockers.merge!(Issues::OpenBlockersQuery.call(issues:))
    end

    sig { void }
    def update_affected
      @affected.each do # mutineer:disable-line collection_method -- map sends
        update_card(it)
      end
    end

    sig { void }
    def update_parents
      @parents.each do # mutineer:disable-line collection_method -- map sends
        update_card(it)
      end
    end

    sig do
      params(parent_ids: T::Array[T.nilable(Integer)])
        .returns(T::Array[Issue])
    end
    def load_parents(parent_ids)
      ids = parent_ids.compact.uniq
      ids -= (@changed + @affected).map(&:id)

      Issue.where(id: ids)
        .preload(:project, :labels).to_a
    end

    sig { returns(T::Array[Issue]) }
    def load_affected
      changed_ids = @changed.map(&:id)
      affected_ids = Issues::Link.link_type_blocks
        .where(source_issue_id: changed_ids)
        .pluck(:target_issue_id)
      Issue.where(id: affected_ids - changed_ids).preload(:labels).to_a
    end

    sig { params(issue: Issue).void }
    def place_card(issue)
      project = T.must(issue.project)
      Turbo::StreamsChannel.broadcast_action_to(
        T.must(issue.user).issues_stream_name,
        action: :place_card,
        target: Issues::BoardComponent.column_id(project, issue.status),
        attributes: {
          "board" => Issues::BoardComponent.target_id(project),
          "panels" => panel_ids(issue),
          "previous-card" => previous_card_id(issue)
        },
        renderable: live_card(issue),
        layout: false
      )
    end

    sig { params(issue: Issue).void }
    def update_card(issue)
      Turbo::StreamsChannel.broadcast_action_to(
        T.must(issue.user).issues_stream_name,
        action: :update_card,
        target: Issues::IssueCardComponent.target_id(issue),
        attributes: {
          "board" => Issues::BoardComponent.target_id(T.must(issue.project)),
          "panels" => panel_ids(issue)
        },
        renderable: live_card(issue),
        layout: false
      )
    end

    sig { params(issue: Issue).returns(Issues::LiveCardComponent) }
    def live_card(issue)
      Issues::LiveCardComponent.new(
        issue:,
        blockers: @blockers.fetch(issue.id, []),
        sub_issues: @sub_issues.fetch(issue.id, [])
      )
    end

    sig { params(issue: Issue).returns(String) }
    def panel_ids(issue)
      [
        Issues::BlockersPanelComponent.panel_id(issue),
        Issues::SubIssuesPanelComponent.panel_id(issue)
      ].join(" ")
    end

    sig { params(issue: Issue).returns(T.nilable(String)) }
    def previous_card_id(issue)
      previous = Issue
        .where(project_id: issue.project_id, status: issue.status)
        .where(position: ...issue.position)
        .order(position: :desc)
        .first
      previous && Issues::IssueCardComponent.target_id(previous)
    end
  end
end

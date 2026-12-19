# typed: strict

module Issues
  class ActivityRecorder
    sig { params(token: T.nilable(Api::Token)).void }
    def initialize(token: nil)
      @token = token
      @entries = T.let([], T::Array[Issues::ActivityEntry])
    end

    sig { returns(T::Array[Issues::ActivityEntry]) }
    def entries
      @entries.dup
    end

    sig do
      params(issue: Issue, block: T.proc.returns(T::Boolean))
        .returns(T::Boolean)
    end
    def save(issue, &block)
      Issue.transaction do
        saved = block.call
        record_changes(issue) if saved
        saved
      end
    end

    sig do
      params(issue: Issue, block: T.proc.returns(T::Boolean))
        .returns(T::Boolean)
    end
    def create(issue, &block)
      Issue.transaction do
        saved = block.call
        record_created(issue) if saved
        saved
      end
    end

    sig { returns(Integer) }
    def backfill_created
      count = 0
      Issue
        .where.not(id: Issues::ActivityEntry.kind_created.select(:issue_id))
        .find_each do |issue|
          Issues::ActivityEntry.create!(
            issue:, kind: :created, created_at: issue.created_at
          )
          count += 1
        end
      count
    end

    sig { params(link: Issues::Link).returns(T::Boolean) }
    def add_link(link)
      Issue.transaction do
        saved = link.save
        record_link(:link_added, link) if saved
        saved
      end
    end

    sig { params(link: Issues::Link).void }
    def remove_link(link)
      Issue.transaction do
        link.destroy!
        record_link(:link_removed, link)
      end
    end

    private

    sig { params(issue: Issue).void }
    def record_created(issue)
      create_entry(issue:, kind: :created, created_at: issue.created_at)
    end

    sig { params(issue: Issue).void }
    def record_changes(issue)
      changes = issue.saved_changes
      if changes.key?("status")
        from, to = changes.fetch("status")
        create_entry(
          issue:,
          kind: :status_changed,
          from_value: Issue.statuses[from],
          to_value: Issue.statuses[to]
        )
      end
      if changes.key?("pr_url")
        from, to = changes.fetch("pr_url")
        create_entry(
          issue:, kind: :pr_url_changed, from_value: from, to_value: to
        )
      end
      record_parent_change(issue, changes) if changes.key?("parent_id")
    end

    sig do
      params(
        issue: Issue,
        changes: T::Hash[T.any(String, Symbol), T.untyped]
      ).void
    end
    def record_parent_change(issue, changes)
      from, to = changes.fetch("parent_id").map do |id|
        id && Issue.find(id).identifier
      end
      create_entry(
        issue:, kind: :parent_changed, from_value: from, to_value: to
      )
    end

    sig { params(kind: Symbol, link: Issues::Link).void }
    def record_link(kind, link)
      source = T.must(link.source_issue)
      target = T.must(link.target_issue)
      record_link_side(kind, source, target, reading(link, source))
      record_link_side(kind, target, source, reading(link, target))
    end

    sig { params(link: Issues::Link, issue: Issue).returns(String) }
    def reading(link, issue)
      Issues::Link::READINGS.fetch(link.spelling_for(issue))
    end

    sig do
      params(
        kind: Symbol,
        issue: Issue,
        other: Issue,
        reading: String
      ).void
    end
    def record_link_side(kind, issue, other, reading)
      create_entry(
        issue:,
        kind:,
        link_reading: reading,
        other_issue: other,
        other_issue_identifier: other.identifier
      )
    end

    sig { params(attributes: T.untyped).void }
    def create_entry(**attributes)
      @entries << Issues::ActivityEntry.create!(
        api_token_name: @token&.name, **attributes
      )
    end
  end
end

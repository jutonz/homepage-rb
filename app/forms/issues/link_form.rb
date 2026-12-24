# typed: strict

module Issues
  class LinkForm
    include ActiveModel::Model

    TYPES = T.let(Issues::Link::READINGS.keys.freeze, T::Array[String])

    sig { returns(Issue) }
    attr_reader :issue

    sig { returns(T.nilable(String)) }
    attr_reader :type

    sig { returns(T.nilable(Issue)) }
    attr_reader :other_issue

    validates(
      :type,
      inclusion: {
        in: TYPES,
        message: "must be #{TYPES.to_sentence(last_word_connector: " or ")}"
      }
    )
    validate(:other_issue_found)

    sig do
      params(
        issue: Issue,
        type: T.nilable(String),
        other_issue: T.nilable(Issue),
        recorder: Issues::ActivityRecorder
      ).void
    end
    def initialize(issue:, type:, other_issue:, recorder:)
      @issue = issue
      @type = type
      @other_issue = other_issue
      @recorder = recorder
    end

    sig { returns(T::Boolean) }
    def save
      return false unless valid?

      link = Issues::Link.new(oriented_attributes)
      saved = Issue.transaction do
        @recorder.add_link(link).tap { cancel_duplicate(link) if it }
      end
      return true if saved

      link.errors.each do |error|
        errors.add(field_for(error.attribute), error.message)
      end
      false
    end

    sig { returns(T.nilable(Issues::Link)) }
    def existing_link
      return unless valid?

      attributes = oriented_attributes
      links = Issues::Link.where(link_type: attributes[:link_type])
      if type == "related"
        pair = [issue.id, T.must(other_issue).id]
        links.find_by(source_issue_id: pair, target_issue_id: pair)
      else
        links.find_by(attributes.slice(:source_issue, :target_issue))
      end
    end

    private

    sig { returns(T::Hash[Symbol, T.untyped]) }
    def oriented_attributes
      link_type, sides = Issues::Link::SPELLINGS.find { it.last.include?(type) }
      if T.must(sides).first == type
        {source_issue: issue, target_issue: other_issue, link_type:}
      else
        {source_issue: other_issue, target_issue: issue, link_type:}
      end
    end

    sig { params(link: Issues::Link).void }
    def cancel_duplicate(link)
      duplicate = T.must(link.source_issue)
      return unless link.link_type_duplicate?
      return if Issue::CLOSED_STATUSES.include?(duplicate.status)

      @recorder.save(duplicate) do
        duplicate.status = "cancelled"
        duplicate.save_with_number ||
          raise(ActiveRecord::RecordInvalid, duplicate)
      end
    end

    sig { params(attribute: Symbol).returns(Symbol) }
    def field_for(attribute)
      (attribute == :link_type) ? :type : :issue
    end

    sig { void }
    def other_issue_found
      errors.add(:issue, "not found") if other_issue.nil?
    end
  end
end

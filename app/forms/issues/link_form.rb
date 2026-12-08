# typed: strict

module Issues
  class LinkForm
    include ActiveModel::Model

    TYPES = T.let(%w[blocks blocked_by related].freeze, T::Array[String])

    sig { returns(Issue) }
    attr_reader :issue

    sig { returns(T.nilable(String)) }
    attr_reader :type

    sig { returns(T.nilable(Issue)) }
    attr_reader :other_issue

    validates(
      :type,
      inclusion: {in: TYPES, message: "must be blocks, blocked_by or related"}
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
      return true if @recorder.add_link(link)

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
      case type
      when "blocked_by"
        {source_issue: other_issue, target_issue: issue, link_type: "blocks"}
      when "related"
        {source_issue: issue, target_issue: other_issue, link_type: "related"}
      else
        {source_issue: issue, target_issue: other_issue, link_type: "blocks"}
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

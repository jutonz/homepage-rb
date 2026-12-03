# typed: strict

module Issues
  class IdentifierQuery
    extend T::Sig

    FORMAT = /\A(?<key>.+)-(?<number>[1-9][0-9]*)\z/

    sig do
      params(issues: ActiveRecord::Relation, identifier: String)
        .returns(Issue)
    end
    def self.call(issues:, identifier:)
      new(issues:, identifier:).call
    end

    sig { params(issues: ActiveRecord::Relation, identifier: String).void }
    def initialize(issues:, identifier:)
      @issues = issues
      @identifier = identifier
    end

    sig { returns(Issue) }
    def call
      match = FORMAT.match(@identifier)
      raise(ActiveRecord::RecordNotFound) if match.nil?

      @issues
        .joins(:project)
        .where("lower(issues_projects.key) = lower(?)", match[:key])
        .find_by!(number: match[:number])
    end
  end
end

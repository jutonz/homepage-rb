# typed: strict

module Api
  module Issues
    module LinkEntry
      extend T::Sig

      sig do
        params(type: String, other_issue: Issue)
          .returns(T::Hash[Symbol, T.untyped])
      end
      def self.call(type:, other_issue:)
        {
          type:,
          issue: {
            identifier: other_issue.identifier,
            title: other_issue.title,
            status: other_issue.status
          }
        }
      end
    end
  end
end

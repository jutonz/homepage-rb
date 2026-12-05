# typed: strict

module Issues
  class LinksQuery
    GROUPS = T.let(%w[blocks blocked_by related].freeze, T::Array[String])

    class Result < T::Struct
      const :link, Issues::Link
      const :type, String
      const :other_issue, Issue
    end

    sig { params(issue: Issue).returns(T::Array[Result]) }
    def self.call(issue:)
      outgoing = issue.source_links.includes(target_issue: :project).map do
        Result.new(
          link: it,
          type: it.link_type_related? ? "related" : "blocks",
          other_issue: T.must(it.target_issue)
        )
      end
      incoming = issue.target_links.includes(source_issue: :project).map do
        Result.new(
          link: it,
          type: it.link_type_related? ? "related" : "blocked_by",
          other_issue: T.must(it.source_issue)
        )
      end

      (outgoing + incoming).sort_by do
        [GROUPS.index(it.type), it.link.created_at, it.link.id]
      end
    end
  end
end

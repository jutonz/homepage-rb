# typed: strict

module Issues
  class TimelineQuery
    Item = T.type_alias { T.any(Issues::Comment, Issues::ActivityEntry) }

    sig { params(issue: Issue).returns(T::Array[Item]) }
    def self.call(issue:)
      entries = Issues::ActivityEntry.where(issue:)
      comments = Issues::Comment.where(issue:).includes(:issue)
      items = entries.to_a + comments.to_a

      items.sort_by do
        [it.created_at, it.is_a?(Issues::Comment) ? 1 : 0, it.id]
      end
    end
  end
end

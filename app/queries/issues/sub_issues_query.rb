# typed: strict

module Issues
  class SubIssuesQuery
    sig do
      params(issues: T::Enumerable[Issue])
        .returns(T::Hash[Integer, T::Array[Issue]])
    end
    def self.call(issues:)
      Issue
        .where(
          parent_id: issues
            .map(&:id) # mutineer:disable-line collection_method -- quoted as id
        )
        .eager_load(:project)
        .order(:number)
        .group_by { T.must(it.parent_id) }
    end
  end
end

# typed: strict

module Issues
  class DescendantsQuery
    extend T::Sig

    SQL = T.let(<<~SQL.squish, String)
      WITH RECURSIVE descendants(id) AS (
        SELECT id FROM issues WHERE id = :id
        UNION
        SELECT issues.id FROM issues
        JOIN descendants ON issues.parent_id = descendants.id
      )
      SELECT id FROM descendants
    SQL

    sig { params(issue: ::Issue).returns(ActiveRecord::Relation) }
    def self.call(issue:)
      ::Issue.where("issues.id IN (#{SQL})", id: issue.id)
    end
  end
end

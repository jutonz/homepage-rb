# typed: strict

module Issues
  class PageNeighborsQuery
    class Neighbors < T::Struct
      const :previous_id, T.nilable(Integer)
      const :next_id, T.nilable(Integer)
    end

    sig do
      params(page: ActiveRecord::Relation).returns(Neighbors)
    end
    def self.call(page:)
      new(page:).call
    end

    sig { params(page: ActiveRecord::Relation).void }
    def initialize(page:)
      @page = page
    end

    sig { returns(Neighbors) }
    def call
      offset = T.unsafe(@page).offset_value
      limit = T.unsafe(@page).limit_value
      # `includes` would make `pick` join issues_projects.
      base = @page.except(:limit, :offset, :includes)
      Neighbors.new(
        previous_id: offset.positive? ? base.offset(offset - 1).pick(:id) : nil,
        next_id: base.offset(offset + limit).pick(:id)
      )
    end
  end
end

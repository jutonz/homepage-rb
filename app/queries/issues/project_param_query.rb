# typed: strict

module Issues
  class ProjectParamQuery
    sig do
      params(projects: ActiveRecord::Relation, param: String)
        .returns(Issues::Project)
    end
    def self.call(projects:, param:)
      project = Issues::ProjectKeyQuery.find_by(projects:, key: param)
      return project if project
      if Issues::IssueParamQuery::DATABASE_ID.match?(param)
        return projects.find(param)
      end

      raise(ActiveRecord::RecordNotFound)
    end
  end
end

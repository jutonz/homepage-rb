# typed: strict

module Issues
  class PathLookup
    class NonCanonicalPath < StandardError
    end

    sig { params(request: ActionDispatch::Request, user: User).void }
    def initialize(request:, user:)
      @request = request
      @user = user
    end

    sig { params(key: Symbol).returns(Issue) }
    def issue(key = :issue_id)
      canonical(
        key,
        Issues::IssueParamQuery.call(
          issues: IssuePolicy.scope_for(@user), param: param(key)
        )
      )
    end

    sig { params(key: Symbol).returns(Issues::Project) }
    def project(key = :project_id)
      canonical(
        key,
        Issues::ProjectParamQuery.call(
          projects: Issues::ProjectPolicy.scope_for(@user), param: param(key)
        )
      )
    end

    private

    sig { params(key: Symbol).returns(String) }
    def param(key)
      @request.path_parameters.fetch(key).to_s
    end

    sig do
      type_parameters(:R)
        .params(
          key: Symbol,
          record: T.all(T.type_parameter(:R), ActiveRecord::Base)
        )
        .returns(T.type_parameter(:R))
    end
    def canonical(key, record)
      return record unless @request.get?
      return record if param(key) == record.to_param

      raise(NonCanonicalPath, location(key, record.to_param))
    end

    sig { params(key: Symbol, value: T.nilable(String)).returns(String) }
    def location(key, value)
      path = Rails.application.routes.url_for(
        @request.path_parameters.merge(key => value, :only_path => true)
      )
      query = @request.query_string
      query.empty? ? path : "#{path}?#{query}"
    end
  end
end

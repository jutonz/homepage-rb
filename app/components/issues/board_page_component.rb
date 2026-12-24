# typed: strict

module Issues
  class BoardPageComponent < ApplicationComponent
    erb_template <<~ERB
      <turbo-frame id="<%= frame_id %>">
        <turbo-stream
          action="append_board_page"
          target="<%= Issues::BoardComponent.column_id(@project, @status) %>"
          board="<%= Issues::BoardComponent.target_id(@project) %>"
        ><template><% @issues.each do |issue| %><%= render(
          Issues::LiveCardComponent.new(
            issue:, blockers: @blockers.fetch(issue.id, []),
            sub_issues: @sub_issues.fetch(issue.id, [])
          )
        ) %><% end %><% if @cursor %><%= render(
          Issues::BoardColumnLoaderComponent.new(
            project: @project, status: @status, cursor: @cursor
          )
        ) %><% end %></template></turbo-stream>
      </turbo-frame>
    ERB

    sig do
      params(
        project: Issues::Project,
        status: String,
        issues: T::Array[Issue],
        cursor: T.nilable(Integer),
        blockers: T::Hash[Integer, T::Array[Issue]],
        sub_issues: T::Hash[Integer, T::Array[Issue]]
      ).void
    end
    def initialize(project:, status:, issues:, cursor:, blockers:, sub_issues:)
      @project = project
      @status = status
      @issues = issues
      @cursor = cursor
      @blockers = blockers
      @sub_issues = sub_issues
    end

    private

    sig { returns(String) }
    def frame_id
      Issues::BoardColumnLoaderComponent.frame_id(@project, @status)
    end
  end
end

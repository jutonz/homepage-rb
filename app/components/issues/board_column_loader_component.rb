# typed: strict

module Issues
  class BoardColumnLoaderComponent < ApplicationComponent
    erb_template <<~ERB
      <turbo-frame
        id="<%= self.class.frame_id(@project, @status) %>"
        class="block min-h-8"
        loading="lazy"
        src="<%= page_path %>"
        data-action="
          turbo:before-fetch-request->issue-board#pageRequest
          turbo:fetch-request-error->issue-board#pageFailed
          turbo:frame-missing->issue-board#pageFailed
        "
      >
        <p
          class="px-4 py-1 text-sm text-fg-muted"
          role="status"
          data-role="page-failure"
          hidden
        >
          Couldn't load more Issues
          <a
            href="<%= page_path %>"
            class="underline"
            data-action="issue-board#retryPage:prevent"
          >Retry</a>
        </p>
      </turbo-frame>
    ERB

    sig { params(project: Issues::Project, status: String).returns(String) }
    def self.frame_id(project, status)
      "#{Issues::BoardComponent.column_id(project, status)}_more"
    end

    sig do
      params(project: Issues::Project, status: String, cursor: Integer).void
    end
    def initialize(project:, status:, cursor:)
      @project = project
      @status = status
      @cursor = cursor
    end

    private

    sig { returns(String) }
    def page_path
      project_board_column_path(@project, @status, after: @cursor)
    end
  end
end

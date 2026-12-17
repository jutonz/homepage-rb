# typed: strict

module Issues
  class HeaderTitleComponent < ApplicationComponent
    erb_template <<~ERB
      <span id="<%= self.class.target_id(@issue) %>"><%=
        @issue.identifier %> <%= @issue.title %></span>
    ERB

    sig { params(issue: Issue).returns(String) }
    def self.target_id(issue)
      ActionView::RecordIdentifier.dom_id(issue, :header_title)
    end

    sig { params(issue: Issue).void }
    def initialize(issue:)
      @issue = T.let(issue, Issue)
    end
  end
end

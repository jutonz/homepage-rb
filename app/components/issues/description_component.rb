# typed: strict

module Issues
  class DescriptionComponent < ApplicationComponent
    erb_template <<~ERB
      <div id="<%= self.class.target_id(@issue) %>">
        <%= render(MarkdownComponent.new(markdown: @issue.description)) %>
      </div>
    ERB

    sig { params(issue: Issue).returns(String) }
    def self.target_id(issue)
      ActionView::RecordIdentifier.dom_id(issue, :description)
    end

    sig { params(issue: Issue).void }
    def initialize(issue:)
      @issue = T.let(issue, Issue)
    end
  end
end

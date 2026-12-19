# typed: strict

module Issues
  class DescriptionComponent < ApplicationComponent
    erb_template <<~ERB
      <%= tag.div(id: self.class.target_id(@issue), class: card_class) do %>
        <%= render(MarkdownComponent.new(markdown: @issue.description)) %>
      <% end %>
    ERB

    sig { params(issue: Issue).returns(String) }
    def self.target_id(issue)
      ActionView::RecordIdentifier.dom_id(issue, :description)
    end

    sig { params(issue: Issue).void }
    def initialize(issue:)
      @issue = T.let(issue, Issue)
    end

    private

    CARD_CLASS = "rounded-lg border border-line bg-surface p-4"

    sig { returns(T.nilable(String)) }
    def card_class
      CARD_CLASS if @issue.description.present?
    end
  end
end

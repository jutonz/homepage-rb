# typed: strict

module Issues
  class PaletteParentActionComponent < ApplicationComponent
    erb_template <<~ERB
      <button
        type="button"
        id="<%= self.class.target_id(@issue) %>"
        commandfor="<%= Issues::KeyboardShortcutsComponent::PALETTE_ID %>"
        command="--add-parent"
        data-role="palette-result"
        data-palette-action="<%= label %>"
        class="
          flex w-full justify-between px-3 py-2 rounded-sm
          data-active:bg-sky-100 dark:data-active:bg-sky-950
        "
      ><span><%= label %></span></button>
    ERB

    sig { params(issue: Issue).returns(String) }
    def self.target_id(issue)
      ActionView::RecordIdentifier.dom_id(issue, :palette_parent_action)
    end

    sig { params(issue: Issue).returns(String) }
    def self.chip_id(issue)
      ActionView::RecordIdentifier.dom_id(issue, :palette_parent_chip)
    end

    sig { params(issue: Issue).returns(String) }
    def self.label_for(issue)
      issue.parent_id ? "Change parent" : "Add parent"
    end

    sig { params(issue: Issue).void }
    def initialize(issue:)
      @issue = T.let(issue, Issue)
    end

    private

    sig { returns(String) }
    def label
      self.class.label_for(@issue)
    end
  end
end

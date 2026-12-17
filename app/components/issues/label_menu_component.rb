# typed: strict

module Issues
  class LabelMenuComponent < ApplicationComponent
    ROW_CLASS = T.let(
      "
        flex w-full cursor-pointer items-center gap-2 px-3 py-1.5 text-left
        text-sm text-gray-700 hover:bg-gray-100 has-focus:bg-gray-100
      ".squish,
      String
    )

    erb_template <<~ERB
      <button
        type="button"
        popovertarget="<%= menu_id %>"
        aria-label="Change labels"
        class="
          inline-flex size-6 cursor-pointer items-center justify-center
          rounded-full border border-dashed border-gray-300 text-gray-500
          hover:border-gray-400 hover:text-gray-700 focus:outline-none
          focus-visible:ring-2 focus-visible:ring-sky-500
          focus-visible:ring-offset-2
        "
      >+</button>
      <div
        id="<%= menu_id %>"
        popover
        data-controller="label-menu"
        data-action="
          beforetoggle->label-menu#reset
          keydown->label-menu#navigate
          change->label-menu#submit
        "
        class="
          m-0 mt-1 w-60 max-w-[calc(100vw-2rem)] rounded-lg border
          border-gray-200 bg-white text-sm shadow-lg
          [position-area:bottom_span-right]
          [position-try:flip-inline,flip-block,flip-block_flip-inline,top]
        "
      >
        <input
          type="text"
          autofocus
          autocomplete="off"
          placeholder="Change labels…"
          aria-label="Filter labels"
          data-label-menu-target="filter"
          data-action="input->label-menu#filter"
          class="
            block w-full border-0 border-b border-gray-200 px-3 py-2 text-sm
            focus:ring-0
          "
        >
        <form
          action="<%= helpers.issue_label_set_path(@issue) %>"
          method="post"
          data-label-menu-target="form"
          class="max-h-72 overflow-y-auto py-1"
        >
          <input type="hidden" name="_method" value="patch">
          <input
            type="hidden"
            name="authenticity_token"
            value="<%= helpers.form_authenticity_token %>"
          >
          <input type="hidden" name="label_ids[]" value="">
          <% @labels.each do |label| %>
            <label
              class="<%= ROW_CLASS %>"
              data-label-menu-target="option"
              data-label="<%= label.name %>"
            >
              <input
                type="checkbox"
                name="label_ids[]"
                value="<%= label.id %>"
                <%= "checked" if @attached_ids.include?(label.id) %>
                class="size-4 rounded border-gray-300 text-sky-600"
              >
              <span class="min-w-0 flex-1 truncate"><%= label.name %></span>
            </label>
          <% end %>
          <% if @labels.empty? %>
            <p class="px-3 py-1.5 text-gray-500">
              No Labels yet.
              <%= link_to("Create a Label", helpers.new_label_path,
                class: "text-blue-600 hover:text-blue-800") %>
            </p>
          <% end %>
          <p
            hidden
            data-label-menu-target="empty"
            class="px-3 py-1.5 text-gray-500"
          >No Labels match.</p>
        </form>
      </div>
    ERB

    sig do
      params(issue: Issue, attached: T::Array[Issues::Label]).void
    end
    def initialize(issue:, attached:)
      @issue = issue
      @attached_ids = T.let(attached.map(&:id), T::Array[T.nilable(Integer)])
      @labels = T.let(
        Issues::Label.where(user_id: issue.user_id).in_name_order.to_a,
        T::Array[Issues::Label]
      )
    end

    private

    sig { returns(String) }
    def menu_id
      "#{ActionView::RecordIdentifier.dom_id(@issue)}_label_menu"
    end
  end
end

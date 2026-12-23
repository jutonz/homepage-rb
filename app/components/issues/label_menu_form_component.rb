# typed: strict

module Issues
  class LabelMenuFormComponent < ApplicationComponent
    ROW_CLASS = T.let(
      "
        flex w-full cursor-pointer items-center gap-2 px-3 py-1.5 text-left
        text-sm text-fg-secondary hover:bg-surface-strong
        has-focus:bg-surface-strong
      ".squish,
      String
    )

    erb_template <<~ERB
      <form
        action="<%= helpers.issue_label_set_path(@issue) %>"
        method="post"
        id="<%= self.class.form_id(@issue) %>"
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
              class="size-4 rounded border-line-strong text-sky-600"
            >
            <span class="min-w-0 flex-1 truncate"><%= label.name %></span>
          </label>
        <% end %>
        <% if @labels.empty? %>
          <p class="px-3 py-1.5 text-fg-muted">
            No Labels yet.
            <%= link_to("Create a Label", helpers.new_label_path,
              class: "text-blue-600 dark:text-blue-400 " \
                "hover:text-blue-800 dark:hover:text-blue-300") %>
          </p>
        <% end %>
        <p
          hidden
          data-label-menu-target="empty"
          class="px-3 py-1.5 text-fg-muted"
        >No Labels match.</p>
      </form>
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

    sig { params(issue: Issue).returns(String) }
    def self.form_id(issue)
      "#{ActionView::RecordIdentifier.dom_id(issue)}_label_form"
    end
  end
end

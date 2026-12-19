# typed: strict

module Issues
  class ActivityEntryComponent < ApplicationComponent
    erb_template <<~ERB
      <li
        id="<%= self.class.target_id(@entry) %>"
        class="flex items-start gap-2 py-1 text-sm text-fg-secondary"
      >
        <% case @entry.kind %>
        <% when "status_changed" %>
        <svg viewBox="0 0 16 16" fill="currentColor"
          class="mt-0.5 size-4 shrink-0 text-fg-subtle" aria-hidden="true">
          <path fill-rule="evenodd" clip-rule="evenodd"
            d="M10.47 2.22a.75.75 0 0 1 1.06 0l2.25 2.25a.75.75 0 0 1
              0 1.06l-2.25 2.25a.75.75 0 1
              1-1.06-1.06l.97-.97H5.75a.75.75 0 0 1
              0-1.5h5.69l-.97-.97a.75.75 0 0 1 0-1.06Zm-4.94 6a.75.75
              0 0 1 0 1.06l-.97.97h5.69a.75.75 0 0 1 0
              1.5H4.56l.97.97a.75.75 0 1 1-1.06
              1.06l-2.25-2.25a.75.75 0 0 1 0-1.06l2.25-2.25a.75.75 0
              0 1 1.06 0Z" />
        </svg>
        <% when "pr_url_changed" %>
        <svg viewBox="0 0 16 16" fill="currentColor"
          class="mt-0.5 size-4 shrink-0 text-fg-subtle" aria-hidden="true">
          <path fill-rule="evenodd" clip-rule="evenodd"
            d="M4.78 4.97a.75.75 0 0 1 0 1.06L2.81 8l1.97 1.97a.75.75
              0 1 1-1.06 1.06l-2.5-2.5a.75.75 0 0 1
              0-1.06l2.5-2.5a.75.75 0 0 1 1.06 0ZM11.22 4.97a.75.75 0
              0 0 0 1.06L13.19 8l-1.97 1.97a.75.75 0 1 0 1.06
              1.06l2.5-2.5a.75.75 0 0 0 0-1.06l-2.5-2.5a.75.75 0 0
              0-1.06 0ZM8.856 2.008a.75.75 0 0 1 .636.848l-1.5
              10.5a.75.75 0 0 1-1.484-.212l1.5-10.5a.75.75 0 0 1
              .848-.636Z" />
        </svg>
        <% when "link_added" %>
        <svg viewBox="0 0 16 16" fill="currentColor"
          class="mt-0.5 size-4 shrink-0 text-fg-subtle" aria-hidden="true">
          <path fill-rule="evenodd" clip-rule="evenodd"
            d="M8.914 6.025a.75.75 0 0 1 1.06 0 3.5 3.5 0 0 1 0
              4.95l-2 2a3.5 3.5 0 0 1-5.396-4.402.75.75 0 0 1
              1.251.827 2 2 0 0 0 3.085 2.514l2-2a2 2 0 0 0
              0-2.828.75.75 0 0 1 0-1.06Z" />
          <path fill-rule="evenodd" clip-rule="evenodd"
            d="M7.086 9.975a.75.75 0 0 1-1.06 0 3.5 3.5 0 0 1
              0-4.95l2-2a3.5 3.5 0 0 1 5.396 4.402.75.75 0 0
              1-1.251-.827 2 2 0 0 0-3.085-2.514l-2 2a2 2 0 0 0 0
              2.828.75.75 0 0 1 0 1.06Z" />
        </svg>
        <% when "link_removed" %>
        <svg viewBox="0 0 16 16" fill="currentColor"
          class="mt-0.5 size-4 shrink-0 text-fg-subtle" aria-hidden="true">
          <path
            d="M3.28 2.22a.75.75 0 0 0-1.06 1.06l10.5 10.5a.75.75 0 1
              0 1.06-1.06l-2.999-3a3.5 3.5 0 0 0-.806-3.695.75.75 0 0
              0-1.06 1.061c.374.374.569.861.584 1.352L7.116
              6.055l1.97-1.97a2 2 0 0 1 3.208 2.3.75.75 0 0 0
              1.346.662 3.501 3.501 0 0 0-5.615-4.022l-1.97 1.97L3.28
              2.22ZM3.705 9.616a.75.75 0 0 0-1.345-.663 3.501 3.501 0
              0 0 5.615 4.022l.379-.379a.75.75 0 0
              0-1.061-1.06l-.379.378a2 2 0 0 1-3.209-2.298Z" />
        </svg>
        <% when "parent_changed" %>
        <svg viewBox="0 0 16 16" fill="currentColor"
          class="mt-0.5 size-4 shrink-0 text-fg-subtle" aria-hidden="true">
          <path fill-rule="evenodd" clip-rule="evenodd"
            d="M14 13.25a.75.75 0 0 0-.75-.75h-6.5V4.56l.97.97a.75.75
              0 0 0 1.06-1.06L6.53 2.22a.75.75 0 0 0-1.06 0L3.22
              4.47a.75.75 0 0 0 1.06 1.06l.97-.97v8.69c0
              .414.336.75.75.75h7.25a.75.75 0 0 0 .75-.75Z" />
        </svg>
        <% when "created" %>
        <svg viewBox="0 0 16 16" fill="currentColor"
          class="mt-0.5 size-4 shrink-0 text-fg-subtle" aria-hidden="true">
          <path
            d="M7.25 2.75a.75.75 0 0 1 1.5 0v4.5h4.5a.75.75 0 0 1 0
              1.5h-4.5v4.5a.75.75 0 0 1-1.5 0v-4.5h-4.5a.75.75 0 0 1
              0-1.5h4.5v-4.5Z" />
        </svg>
        <% else %>
          <% raise_missing_icon %>
        <% end %>
        <span>
          <%= sentence %>
          <span class="text-fg-muted">
            <%= render(RelativeTimeComponent.new(time: @entry.created_at)) %>
            <% if @entry.api_token_name %>
              via <%= @entry.api_token_name %>
            <% end %>
          </span>
        </span>
      </li>
    ERB

    sig { params(entry: Issues::ActivityEntry).returns(String) }
    def self.target_id(entry)
      ActionView::RecordIdentifier.dom_id(entry)
    end

    sig { params(entry: Issues::ActivityEntry).void }
    def initialize(entry:)
      @entry = T.let(entry, Issues::ActivityEntry)
    end

    private

    sig { returns(T.noreturn) }
    def raise_missing_icon
      raise(ArgumentError, "No icon for kind #{@entry.kind}")
    end

    sig { returns(T.any(String, ActiveSupport::SafeBuffer)) }
    def sentence
      case @entry.kind
      when "status_changed"
        "Changed the status from #{@entry.from_value} to #{@entry.to_value}"
      when "pr_url_changed"
        pr_url_sentence
      when "parent_changed"
        parent_sentence
      when "created"
        "Created the Issue"
      else
        link_sentence
      end
    end

    sig { returns(ActiveSupport::SafeBuffer) }
    def pr_url_sentence
      from = @entry.from_value
      to = @entry.to_value
      if from.nil?
        safe_join(["Set the PR URL to ", url_link(to)])
      elsif to.nil?
        safe_join(["Removed the PR URL ", url_link(from)])
      else
        safe_join([
          "Changed the PR URL from ", url_link(from), " to ", url_link(to)
        ])
      end
    end

    sig { returns(String) }
    def parent_sentence
      from = @entry.from_value
      to = @entry.to_value
      if from.nil?
        "Set the parent to #{to}"
      elsif to.nil?
        "Removed the parent #{from}"
      else
        "Changed the parent from #{from} to #{to}"
      end
    end

    sig { returns(ActiveSupport::SafeBuffer) }
    def link_sentence
      verb = (@entry.kind == "link_added") ? "Added" : "Removed"
      safe_join([
        "#{verb} a #{@entry.link_reading} link to ", other_issue_label
      ])
    end

    sig { returns(T.nilable(T.any(String, ActiveSupport::SafeBuffer))) }
    def other_issue_label
      identifier = @entry.other_issue_identifier
      other_id = @entry.other_issue_id
      return identifier if other_id.nil?

      link_to(
        identifier,
        issue_path(other_id),
        class: "text-blue-600 dark:text-blue-400 hover:text-blue-800 " \
          "dark:hover:text-blue-300"
      )
    end

    sig { params(url: T.nilable(String)).returns(ActiveSupport::SafeBuffer) }
    def url_link(url)
      link_to(
        url,
        url,
        target: "_blank",
        rel: "noopener noreferrer",
        class: "text-blue-600 dark:text-blue-400 hover:text-blue-800 " \
          "dark:hover:text-blue-300"
      )
    end
  end
end

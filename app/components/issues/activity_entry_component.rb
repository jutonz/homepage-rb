# typed: true

module Issues
  class ActivityEntryComponent < ApplicationComponent
    erb_template <<~ERB
      <li class="py-1 text-sm text-gray-700">
        <%= sentence %>
        <span class="text-gray-500">
          <%= render(RelativeTimeComponent.new(time: @entry.created_at)) %>
          <% if @entry.api_token_name %>
            via <%= @entry.api_token_name %>
          <% end %>
        </span>
      </li>
    ERB

    def initialize(entry:)
      @entry = entry
    end

    private

    def sentence
      case @entry.kind
      when "status_changed"
        "Changed the status from #{@entry.from_value} to #{@entry.to_value}"
      when "pr_url_changed"
        pr_url_sentence
      when "parent_changed"
        parent_sentence
      else
        link_sentence
      end
    end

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

    def link_sentence
      verb = (@entry.kind == "link_added") ? "Added" : "Removed"
      safe_join([
        "#{verb} a #{@entry.link_reading} link to ", other_issue_label
      ])
    end

    def other_issue_label
      identifier = @entry.other_issue_identifier
      other_id = @entry.other_issue_id
      return identifier if other_id.nil?

      link_to(
        identifier,
        issue_path(other_id),
        class: "text-blue-600 hover:text-blue-800"
      )
    end

    def url_link(url)
      link_to(
        url,
        url,
        target: "_blank",
        rel: "noopener noreferrer",
        class: "text-blue-600 hover:text-blue-800"
      )
    end
  end
end

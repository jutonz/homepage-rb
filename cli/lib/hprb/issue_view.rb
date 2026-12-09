module Hprb
  class IssueView
    TEXT_KEYS = [
      "identifier", "title", "status", "project_key", "pr_url",
      "description"
    ]

    def self.from_response(body, origin)
      new(copy_issue(body, origin), IssueLinks.new([]))
    end

    def self.from_show_response(body, origin)
      issue = copy_issue(body, origin)
      links = IssueLinks.from_entries(body["issue"]["links"], origin)
      issue["links"] = links.entries
      new(issue, links)
    end

    def self.copy_issue(body, origin)
      entry = body["issue"]
      unexpected = Error.new("unexpected response from #{origin}")
      raise(unexpected) unless valid_entry?(entry)
      issue = {}
      TEXT_KEYS.each { |key| issue[key] = entry[key] }
      issue
    end

    def self.valid_entry?(entry)
      return false unless entry.is_a?(Hash)
      TEXT_KEYS.all? do |key|
        value = entry[key]
        entry.key?(key) &&
          (value.is_a?(String) || (key == "pr_url" && value.nil?))
      end
    end

    def initialize(issue, links)
      @issue = issue
      @links = links
    end

    def identifier
      @issue["identifier"]
    end

    def to_json
      JSON.generate({"issue" => @issue})
    end

    def lines
      out = ["#{@issue["identifier"]}  #{@issue["title"]}"]
      out << "Status: #{@issue["status"]}"
      out << "PR: #{@issue["pr_url"]}" unless @issue["pr_url"].nil?
      link_lines = @links.lines
      unless link_lines.empty?
        out << ""
        link_lines.each { |line| out << line }
      end
      text = @issue["description"]
      unless text.empty?
        out << ""
        text.split("\n").each { |line| out << line }
      end
      out
    end
  end
end

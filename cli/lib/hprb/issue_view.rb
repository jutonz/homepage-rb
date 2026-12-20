module Hprb
  class IssueView
    TEXT_KEYS = [
      "identifier", "title", "status", "project_key", "pr_url",
      "description"
    ]

    def self.from_response(body, origin)
      new(copy_issue(body, origin), SubIssues.new([]), IssueLinks.new([]))
    end

    def self.from_show_response(body, origin)
      issue = copy_issue(body, origin)
      sub_issues = SubIssues.from_entries(body["issue"]["sub_issues"], origin)
      links = IssueLinks.from_entries(body["issue"]["links"], origin)
      issue["sub_issues"] = sub_issues.entries
      issue["links"] = links.entries
      new(issue, sub_issues, links)
    end

    def self.copy_issue(body, origin)
      entry = body["issue"]
      unexpected = Error.new("unexpected response from #{origin}")
      raise(unexpected) unless valid_entry?(entry) && valid_family?(entry)
      issue = {}
      TEXT_KEYS.each { |key| issue[key] = entry[key] }
      issue["parent"] = entry["parent"]
      issue["labels"] = entry["labels"]
      issue["url"] = entry["url"]
      issue
    end

    def self.valid_entry?(entry)
      return false unless entry.is_a?(Hash)
      text = TEXT_KEYS.all? do |key|
        value = entry[key]
        entry.key?(key) &&
          (value.is_a?(String) || (key == "pr_url" && value.nil?))
      end
      text && valid_url?(entry["url"])
    end

    def self.valid_url?(value)
      uri = URI.parse(value)
      web = uri.scheme == "http" || uri.scheme == "https"
      web && !uri.host.to_s.empty?
    rescue URI::InvalidURIError
      false
    end

    def self.valid_family?(entry)
      parent = entry["parent"]
      labels = entry["labels"]
      entry.key?("parent") && (parent.nil? || parent.is_a?(String)) &&
        labels.is_a?(Array) && labels.all? { |name| name.is_a?(String) }
    end

    def initialize(issue, sub_issues, links)
      @issue = issue
      @sub_issues = sub_issues
      @links = links
    end

    def identifier
      @issue["identifier"]
    end

    def labels
      @issue["labels"]
    end

    def to_json
      JSON.generate({"issue" => @issue})
    end

    def summary_lines
      [@issue["identifier"], "URL: #{@issue["url"]}"] + family_lines
    end

    def lines
      out = ["#{@issue["identifier"]}  #{@issue["title"]}"]
      out << "URL: #{@issue["url"]}"
      out << "Status: #{@issue["status"]}"
      out << "PR: #{@issue["pr_url"]}" unless @issue["pr_url"].nil?
      family_lines.each { |line| out << line }
      section = @sub_issues.lines + @links.lines
      unless section.empty?
        out << ""
        section.each { |line| out << line }
      end
      text = @issue["description"]
      unless text.empty?
        out << ""
        text.split("\n").each { |line| out << line }
      end
      out
    end

    private

    def family_lines
      out = []
      out << "Parent: #{@issue["parent"]}" unless @issue["parent"].nil?
      names = @issue["labels"]
      out << "Labels: #{names.join(", ")}" unless names.empty?
      out
    end
  end
end

module Hprb
  class IssueView
    TEXT_KEYS = [
      "identifier", "title", "status", "project_key", "pr_url",
      "description"
    ]

    def self.from_response(body, origin)
      entry = body["issue"]
      unexpected = Error.new("unexpected response from #{origin}")
      raise(unexpected) unless valid_entry?(entry)
      issue = {}
      TEXT_KEYS.each { |key| issue[key] = entry[key] }
      new(issue)
    end

    def self.valid_entry?(entry)
      return false unless entry.is_a?(Hash)
      TEXT_KEYS.all? do |key|
        value = entry[key]
        entry.key?(key) &&
          (value.is_a?(String) || (key == "pr_url" && value.nil?))
      end
    end

    def initialize(issue)
      @issue = issue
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
      text = @issue["description"]
      unless text.empty?
        out << ""
        text.split("\n").each { |line| out << line }
      end
      out
    end
  end
end

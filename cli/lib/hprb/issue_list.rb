module Hprb
  class IssueList
    def self.from_response(body, origin)
      entries = body["issues"]
      unexpected = Error.new("unexpected response from #{origin}")
      raise(unexpected) unless entries.is_a?(Array)
      issues = entries.map do |entry|
        raise(unexpected) unless IssueView.valid_entry?(entry)
        issue = {}
        IssueView::TEXT_KEYS.each { |key| issue[key] = entry[key] }
        issue["url"] = entry["url"]
        issue
      end
      new(issues)
    end

    def initialize(issues)
      @issues = issues
    end

    def to_json
      JSON.generate({"issues" => @issues})
    end

    def lines
      return ["No issues."] if @issues.empty?
      id_width = @issues.map { |issue| issue["identifier"].size }.max
      status_width = @issues.map { |issue| issue["status"].size }.max
      @issues.map do |issue|
        "#{issue["identifier"].ljust(id_width)}  " \
          "#{issue["status"].ljust(status_width)}  #{issue["title"]}"
      end
    end
  end
end

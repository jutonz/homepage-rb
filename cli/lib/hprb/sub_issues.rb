module Hprb
  class SubIssues
    CLOSED_STATUSES = ["done", "cancelled"]

    def self.from_entries(entries, origin)
      unexpected = Error.new("unexpected response from #{origin}")
      raise(unexpected) unless entries.is_a?(Array)
      sub_issues = entries.map do |entry|
        raise(unexpected) unless valid_entry?(entry)
        sub_issue = {}
        IssueLinks::ISSUE_KEYS.each { |key| sub_issue[key] = entry[key] }
        sub_issue
      end
      new(sub_issues)
    end

    def self.valid_entry?(entry)
      return false unless entry.is_a?(Hash)
      IssueLinks::ISSUE_KEYS.all? { |key| entry[key].is_a?(String) }
    end

    def initialize(sub_issues)
      @sub_issues = sub_issues
    end

    def entries
      @sub_issues
    end

    def lines
      return [] if @sub_issues.empty?
      id_width = @sub_issues.map { |issue| issue["identifier"].size }.max
      status_width = @sub_issues.map { |issue| issue["status"].size }.max
      out = ["Sub-issues (#{closed_count} of #{@sub_issues.size} closed):"]
      @sub_issues.each do |issue| # mutineer:disable-line collection_method -- the outer each discards it
        out << "  #{issue["identifier"].ljust(id_width)}  " \
          "#{issue["status"].ljust(status_width)}  #{issue["title"]}"
      end
      out
    end

    private

    def closed_count
      closed = @sub_issues.select do |issue|
        CLOSED_STATUSES.include?(issue["status"])
      end
      closed.size
    end
  end
end

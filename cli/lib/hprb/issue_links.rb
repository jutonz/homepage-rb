module Hprb
  class IssueLinks
    LABELS = {
      "blocks" => "Blocks", "blocked_by" => "Blocked by",
      "related" => "Related", "duplicate_of" => "Duplicate of",
      "duplicated_by" => "Duplicated by"
    }
    ISSUE_KEYS = ["identifier", "title", "status"]

    def self.from_entries(entries, origin)
      unexpected = Error.new("unexpected response from #{origin}")
      raise(unexpected) unless entries.is_a?(Array)
      links = entries.map do |entry|
        raise(unexpected) unless valid_entry?(entry)
        issue = {}
        ISSUE_KEYS.each { |key| issue[key] = entry["issue"][key] }
        {"type" => entry["type"], "issue" => issue}
      end
      new(links)
    end

    def self.valid_entry?(entry)
      return false unless entry.is_a?(Hash)
      return false unless entry["type"].is_a?(String)
      issue = entry["issue"]
      return false unless issue.is_a?(Hash)
      ISSUE_KEYS.all? { |key| issue[key].is_a?(String) }
    end

    def initialize(links)
      @links = links
    end

    def entries
      @links
    end

    def lines
      id_width = @links.map { |link| link["issue"]["identifier"].size }.max
      status_width = @links.map { |link| link["issue"]["status"].size }.max
      out = []
      types.each do |type|
        out << "#{LABELS.fetch(type, type)}:"
        @links.each do |link| # mutineer:disable-line collection_method -- the outer each discards it
          next unless link["type"] == type
          issue = link["issue"]
          out << "  #{issue["identifier"].ljust(id_width)}  " \
            "#{issue["status"].ljust(status_width)}  #{issue["title"]}"
        end
      end
      out
    end

    private

    def types
      present = @links.map { |link| link["type"] }.uniq
      known = LABELS.keys.select { |type| present.include?(type) }
      known + present.reject { |type| LABELS.key?(type) }
    end
  end
end

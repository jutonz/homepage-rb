module Hprb
  class CommentList
    def self.from_response(body, origin)
      entries = body["comments"]
      unexpected = Error.new("unexpected response from #{origin}")
      raise(unexpected) unless entries.is_a?(Array)
      new(entries.map { |entry| copy_entry(entry, origin) })
    end

    def self.copy_entry(entry, origin)
      unexpected = Error.new("unexpected response from #{origin}")
      raise(unexpected) unless valid_entry?(entry)
      {
        "id" => entry["id"], "body" => entry["body"],
        "created_at" => entry["created_at"],
        "updated_at" => entry["updated_at"], "via" => entry["via"]
      }
    end

    def self.valid_entry?(entry)
      return false unless entry.is_a?(Hash)
      via = entry["via"]
      entry["id"].is_a?(Integer) && entry["body"].is_a?(String) &&
        entry["created_at"].is_a?(String) &&
        entry["updated_at"].is_a?(String) &&
        entry.key?("via") && (via.nil? || via.is_a?(String))
    end

    def initialize(comments)
      @comments = comments
    end

    def to_json
      JSON.generate({"comments" => @comments})
    end

    def lines
      return ["No comments."] if @comments.empty?
      out = []
      @comments.each do |comment|
        out << "" unless out.empty?
        header = "##{comment["id"]} #{comment["created_at"]}"
        header = "#{header} via #{comment["via"]}" unless comment["via"].nil?
        if comment["updated_at"] > comment["created_at"]
          header = "#{header} (edited)"
        end
        out << header
        comment["body"].split("\n").each { |line| out << line } # mutineer:disable-line collection_method -- the outer each discards it
      end
      out
    end
  end
end

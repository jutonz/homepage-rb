module Hprb
  class GalleryList
    def self.from_response(body, origin)
      entries = body["galleries"]
      unexpected = Error.new("unexpected response from #{origin}")
      raise(unexpected) unless entries.is_a?(Array)
      galleries = entries.map do |entry|
        raise(unexpected) unless valid_entry?(entry)
        {"id" => entry["id"], "name" => entry["name"]}
      end
      new(galleries)
    end

    def self.valid_entry?(entry)
      entry.is_a?(Hash) && entry["id"].is_a?(Integer) &&
        entry["name"].is_a?(String)
    end

    def initialize(galleries)
      @galleries = galleries
    end

    def to_json
      JSON.generate({"galleries" => @galleries})
    end

    def lines
      return ["No galleries."] if @galleries.empty?
      width = @galleries.map { |gallery| gallery["id"].to_s.size }.max
      @galleries.map do |gallery|
        "#{gallery["id"].to_s.rjust(width)}  #{gallery["name"]}"
      end
    end
  end
end

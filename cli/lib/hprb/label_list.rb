module Hprb
  class LabelList
    def self.from_response(body, origin)
      entries = body["labels"]
      unexpected = Error.new("unexpected response from #{origin}")
      raise(unexpected) unless entries.is_a?(Array)
      names = entries.map do |entry|
        raise(unexpected) unless valid_entry?(entry)
        entry["name"]
      end
      new(names)
    end

    def self.created_name(body, origin)
      entry = body["label"]
      return entry["name"] if valid_entry?(entry)
      raise(Error.new("unexpected response from #{origin}"))
    end

    def self.valid_entry?(entry)
      entry.is_a?(Hash) && entry["name"].is_a?(String)
    end

    def initialize(names)
      @names = names
    end

    def to_json
      JSON.generate({"labels" => @names.map { |name| {"name" => name} }})
    end

    def lines
      return ["No labels."] if @names.empty?
      @names
    end
  end
end

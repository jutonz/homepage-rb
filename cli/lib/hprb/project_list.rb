module Hprb
  class ProjectList
    def self.from_response(body, origin)
      entries = body["projects"]
      unexpected = Error.new("unexpected response from #{origin}")
      raise(unexpected) unless entries.is_a?(Array)
      projects = entries.map do |entry|
        raise(unexpected) unless valid_entry?(entry)
        {"key" => entry["key"], "name" => entry["name"]}
      end
      new(projects)
    end

    def self.valid_entry?(entry)
      entry.is_a?(Hash) && entry["key"].is_a?(String) &&
        entry["name"].is_a?(String)
    end

    def initialize(projects)
      @projects = projects
    end

    def to_json
      JSON.generate({"projects" => @projects})
    end

    def lines
      return ["No projects."] if @projects.empty?
      width = @projects.map { |project| project["key"].size }.max
      @projects.map do |project|
        "#{project["key"].ljust(width)}  #{project["name"]}"
      end
    end
  end
end

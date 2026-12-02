require "json"

module Hprb
  class ConfigFile
    attr_reader :path

    def self.default_path(env)
      xdg = env["XDG_CONFIG_HOME"]
      if xdg.is_a?(String) && xdg.start_with?("/")
        return File.join(xdg, "hprb", "config.json")
      end
      home = env.fetch("HOME", "")
      raise(Error.new("HOME is not set")) if home.empty?
      File.join(home, ".config", "hprb", "config.json")
    end

    def initialize(path)
      @path = path
    end

    def read
      return {} unless File.file?(@path)
      data = JSON.parse(File.read(@path))
      raise(Error.new("#{@path} is not a JSON object")) unless data.is_a?(Hash)
      data
    rescue JSON::ParserError
      raise(Error.new("#{@path} is not valid JSON"))
    rescue SystemCallError => error
      raise(Error.new("cannot read #{@path} (#{error.class.name})"))
    end

    def write(url, api_token)
      make_dir(File.dirname(@path))
      body = JSON.generate({"url" => url, "api_token" => api_token})
      # The open mode applies only to a file that open creates.
      File.open(@path, "w", 0o600) { |file| file.write(body + "\n") }
      File.chmod(0o600, @path)
    rescue SystemCallError => error
      raise(Error.new("cannot write #{@path} (#{error.class.name})"))
    end

    private

    def make_dir(dir)
      return if File.directory?(dir)
      make_dir(File.dirname(dir))
      Dir.mkdir(dir, 0o700)
    end
  end
end

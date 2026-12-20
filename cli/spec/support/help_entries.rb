require_relative "../../lib/hprb/help"

module HelpEntries
  def entry(path)
    Hprb::Help::Command.new(
      path:, usage: ["usage: hprb #{path}"], summary: "Do it.",
      options: [["--json", "Print JSON."]], examples: ["hprb #{path}"],
      json: "{}\n"
    )
  end
end

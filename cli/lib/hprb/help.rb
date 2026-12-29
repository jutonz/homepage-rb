module Hprb
  module Help
    class Command
      attr_reader :path, :usage, :summary, :options, :examples, :json

      def initialize(path:, usage:, summary:, options:, examples:, json:)
        @path = path
        @usage = usage
        @summary = summary
        @options = options
        @examples = examples
        @json = json
      end
    end

    TOP_USAGE = "usage: hprb [--json] [--version] <command> [options]"
    HINT = "run 'hprb <command> --help' for details"
    LONG_HELP = ["--help", "--hel", "--he", "--h"]
    HELP_OPTION = ["-h, --help", "Print this help."]
    USER_JSON = <<~JSON
      {
        "url": "https://app.jutonz.com",
        "user": {
          "id": 7,
          "email": "you@example.com"
        }
      }
    JSON
    ISSUE_JSON = <<~JSON
      {
        "issue": {
          "identifier": "INFRA-12",
          "title": "Rotate the backup keys",
          "status": "in_review",
          "project_key": "INFRA",
          "pr_url": "https://github.com/jutonz/homepage-rb/pull/2",
          "description": "Rotate the keys.",
          "parent": "INFRA-9",
          "labels": ["Backup", "Security"],
          "url": "https://app.jutonz.com/issues/INFRA-12"
        }
      }
    JSON
    COMMENT_JSON = <<~JSON
      {
        "comment": {
          "id": 3,
          "body": "Fixed in the next deploy.",
          "created_at": "2026-12-02T10:00:00.000Z",
          "updated_at": "2026-12-02T10:00:00.000Z",
          "via": "agent"
        }
      }
    JSON

    COMMANDS = [
      Command.new(
        path: "login",
        usage: ["usage: hprb login [--url URL]"],
        summary: "Check an API token and save it with the URL.",
        options: [
          ["--url URL", "The app to log in to. Defaults to HPRB_URL,"],
          ["", "then the saved URL, then https://app.jutonz.com."],
          ["--json", "Print the URL and the user as JSON."],
          HELP_OPTION
        ],
        examples: [
          "hprb login",
          "hprb login --url https://app.jutonz.com < token.txt"
        ],
        json: USER_JSON
      ),
      Command.new(
        path: "whoami",
        usage: ["usage: hprb whoami"],
        summary: "Show the URL and the email of the token owner.",
        options: [
          ["--json", "Print the URL and the user as JSON."],
          HELP_OPTION
        ],
        examples: ["hprb whoami"],
        json: USER_JSON
      ),
      Command.new(
        path: "gallery list",
        usage: ["usage: hprb gallery list"],
        summary: "List the id and name of your visible galleries.",
        options: [
          ["--json", "Print the galleries as JSON."],
          HELP_OPTION
        ],
        examples: ["hprb gallery list"],
        json: <<~JSON
          {
            "galleries": [
              {"id": 7, "name": "Holiday"},
              {"id": 1234, "name": "Pets"}
            ]
          }
        JSON
      ),
      Command.new(
        path: "gallery upload",
        usage: ["usage: hprb gallery upload --gallery ID FILE..."],
        summary: "Upload files to one of your galleries.",
        options: [
          ["--gallery ID", "The gallery to upload to. Required."],
          ["--json", "Print each file and its new image id as JSON."],
          HELP_OPTION
        ],
        examples: ["hprb gallery upload --gallery 7 sunset.jpg harbor.jpg"],
        json: <<~JSON
          {
            "images": [
              {"file": "sunset.jpg", "id": 42},
              {"file": "harbor.jpg", "id": 43}
            ]
          }
        JSON
      ),
      Command.new(
        path: "issue list",
        usage: [
          "usage: hprb issue list [--project KEY] [--status LIST | --all]",
          "  [--search TEXT] [--label NAME]..."
        ],
        summary: "List your issues, newest first.",
        options: [
          ["--project KEY", "Show only the issues of this project."],
          ["--status LIST", "Show only these statuses, such as ready,done."],
          ["--all", "Show the issues in every status."],
          ["--search TEXT", "Show only the issues that contain TEXT."],
          ["--label NAME", "Show only the issues with this label. Repeat"],
          ["", "it to require every label."],
          ["--json", "Print the issues as JSON."],
          HELP_OPTION
        ],
        examples: [
          "hprb issue list --project INFRA",
          "hprb issue list --status ready,in_review --label Backup",
          "hprb issue list --all --search vault"
        ],
        json: <<~JSON
          {
            "issues": [
              {
                "identifier": "INFRA-12",
                "title": "Rotate the backup keys",
                "status": "in_progress",
                "project_key": "INFRA",
                "pr_url": null,
                "description": "Rotate the keys.",
                "url": "https://app.jutonz.com/issues/INFRA-12"
              }
            ]
          }
        JSON
      ),
      Command.new(
        path: "issue view",
        usage: ["usage: hprb issue view IDENTIFIER"],
        summary: "Show one issue by its identifier.",
        options: [
          ["--json", "Print the issue, its Sub-issues and its links as JSON."],
          HELP_OPTION
        ],
        examples: ["hprb issue view INFRA-12"],
        json: <<~JSON
          {
            "issue": {
              "identifier": "INFRA-12",
              "title": "Rotate the backup keys",
              "status": "in_progress",
              "project_key": "INFRA",
              "pr_url": null,
              "description": "Rotate the keys.",
              "parent": "INFRA-9",
              "labels": ["Backup", "Security"],
              "url": "https://app.jutonz.com/issues/INFRA-12",
              "sub_issues": [
                {
                  "identifier": "INFRA-15",
                  "title": "Rotate the staging keys",
                  "status": "done"
                }
              ],
              "links": [
                {
                  "type": "blocks",
                  "issue": {
                    "identifier": "INFRA-14",
                    "title": "Restart the backup job",
                    "status": "backlog"
                  }
                }
              ]
            }
          }
        JSON
      ),
      Command.new(
        path: "issue create",
        usage: [
          "usage: hprb issue create --project KEY --title TITLE " \
            "[--status KEY]",
          "  [--description TEXT | --description-file PATH]",
          "  [--label NAME]... [--parent IDENTIFIER]"
        ],
        summary: "Create an issue in one of your projects.",
        options: [
          ["--project KEY", "The project of the issue. Required."],
          ["--title TITLE", "The title of the issue. Required."],
          ["--status KEY", "The status, such as ready. Defaults to backlog."],
          ["--description TEXT", "The description, as Markdown."],
          ["--description-file PATH", "Read the description from PATH, or"],
          ["", "from stdin when PATH is -."],
          ["--label NAME", "Add this label. Repeat it for more labels."],
          ["--parent IDENTIFIER", "The parent issue, in the same project."],
          ["--json", "Print the new issue as JSON."],
          HELP_OPTION
        ],
        examples: [
          "hprb issue create --project INFRA --title \"Rotate the keys\"",
          "hprb issue create --project INFRA --title Plan " \
            "--description-file - < plan.md"
        ],
        json: ISSUE_JSON
      ),
      Command.new(
        path: "issue update",
        usage: [
          "usage: hprb issue update IDENTIFIER [--title TITLE] " \
            "[--status KEY]",
          "  [--pr-url URL] [--description TEXT | --description-file PATH]",
          "  [--add-label NAME]... [--remove-label NAME]... " \
            "[--parent IDENTIFIER]"
        ],
        summary: "Update an issue.",
        options: [
          ["--title TITLE", "The new title."],
          ["--status KEY", "The new status, such as in_review."],
          ["--pr-url URL", "The new PR URL. Write \"\" to clear it."],
          ["--description TEXT", "The new description, as Markdown."],
          ["--description-file PATH", "Read the description from PATH, or"],
          ["", "from stdin when PATH is -."],
          ["--add-label NAME", "Add this label. Repeat it for more labels."],
          ["--remove-label NAME", "Remove this label. Repeat it for more."],
          ["--parent IDENTIFIER", "The new parent. Write \"\" to clear it."],
          ["--json", "Print the updated issue as JSON."],
          HELP_OPTION
        ],
        examples: [
          "hprb issue update INFRA-12 --status in_review --add-label Backup",
          "hprb issue update INFRA-12 --description-file - < plan.md"
        ],
        json: ISSUE_JSON
      ),
      Command.new(
        path: "issue delete",
        usage: ["usage: hprb issue delete IDENTIFIER"],
        summary: "Delete an issue.",
        options: [
          ["--json", "Print the deleted issue as JSON."],
          HELP_OPTION
        ],
        examples: ["hprb issue delete INFRA-12"],
        json: ISSUE_JSON
      ),
      Command.new(
        path: "issue comment list",
        usage: ["usage: hprb issue comment list IDENTIFIER"],
        summary: "List the comments of an issue.",
        options: [
          ["--json", "Print the comments as JSON."],
          HELP_OPTION
        ],
        examples: ["hprb issue comment list INFRA-12"],
        json: <<~JSON
          {
            "comments": [
              {
                "id": 1,
                "body": "Start with the staging keys.",
                "created_at": "2026-12-01T10:00:00.000Z",
                "updated_at": "2026-12-01T10:00:00.000Z",
                "via": null
              }
            ]
          }
        JSON
      ),
      Command.new(
        path: "issue comment add",
        usage: ["usage: hprb issue comment add IDENTIFIER --body-file PATH"],
        summary: "Add a comment to an issue.",
        options: [
          ["--body-file PATH", "Read the body from PATH, or from stdin when"],
          ["", "PATH is -. Required."],
          ["--json", "Print the new comment as JSON."],
          HELP_OPTION
        ],
        examples: [
          "hprb issue comment add INFRA-12 --body-file note.md",
          "hprb issue comment add INFRA-12 --body-file - < note.md"
        ],
        json: COMMENT_JSON
      ),
      Command.new(
        path: "issue comment edit",
        usage: [
          "usage: hprb issue comment edit IDENTIFIER COMMENT_ID " \
            "--body-file PATH"
        ],
        summary: "Replace the body of a comment.",
        options: [
          ["--body-file PATH", "Read the body from PATH, or from stdin when"],
          ["", "PATH is -. Required."],
          ["--json", "Print the edited comment as JSON."],
          HELP_OPTION
        ],
        examples: [
          "hprb issue comment edit INFRA-12 3 --body-file note.md",
          "hprb issue comment edit INFRA-12 3 --body-file - < note.md"
        ],
        json: COMMENT_JSON
      ),
      Command.new(
        path: "issue comment delete",
        usage: ["usage: hprb issue comment delete IDENTIFIER COMMENT_ID"],
        summary: "Delete a comment.",
        options: [
          ["--json", "Print the deleted comment as JSON."],
          HELP_OPTION
        ],
        examples: ["hprb issue comment delete INFRA-12 3"],
        json: COMMENT_JSON
      ),
      Command.new(
        path: "issue link add",
        usage: [
          "usage: hprb issue link add IDENTIFIER",
          "  blocks|blocked_by|related|duplicate_of|duplicated_by OTHER"
        ],
        summary: "Link an issue to another issue.",
        options: [
          ["--json", "Print the new link as JSON."],
          HELP_OPTION
        ],
        examples: [
          "hprb issue link add INFRA-12 blocks INFRA-14",
          "hprb issue link add INFRA-12 duplicate_of INFRA-9"
        ],
        json: <<~JSON
          {
            "link": {
              "type": "related",
              "issue": {
                "identifier": "OPS-4",
                "title": "Move the vault",
                "status": "in_progress"
              }
            }
          }
        JSON
      ),
      Command.new(
        path: "label list",
        usage: ["usage: hprb label list"],
        summary: "List the names of your labels.",
        options: [
          ["--json", "Print the labels as JSON."],
          HELP_OPTION
        ],
        examples: ["hprb label list"],
        json: <<~JSON
          {
            "labels": [
              {"name": "Backup"},
              {"name": "Security"}
            ]
          }
        JSON
      ),
      Command.new(
        path: "label create",
        usage: ["usage: hprb label create NAME"],
        summary: "Create a label.",
        options: [
          ["--json", "Print the new label as JSON."],
          HELP_OPTION
        ],
        examples: ["hprb label create Backup"],
        json: <<~JSON
          {
            "label": {
              "name": "Backup"
            }
          }
        JSON
      ),
      Command.new(
        path: "project list",
        usage: ["usage: hprb project list"],
        summary: "List the key and name of your projects.",
        options: [
          ["--json", "Print the projects as JSON."],
          HELP_OPTION
        ],
        examples: ["hprb project list"],
        json: <<~JSON
          {
            "projects": [
              {"key": "HP", "name": "Homepage"},
              {"key": "INFRA", "name": "Infrastructure"}
            ]
          }
        JSON
      )
    ]

    # Every method reads COMMANDS at call time, so a spec can stub the table.
    def self.text(path)
      return top_level if path.empty?
      command = find(path)
      return command_text(command) unless command.nil?
      return group_text(path) if groups.include?(path)
      nil
    end

    def self.usage(path)
      "#{find(path).usage.join("\n")}\n" \
        "run 'hprb #{path} --help' for details"
    end

    def self.requested(words)
      return nil unless words.any? { |word| help_flag?(word) }
      path = nil
      prefix = ""
      words.each do |word|
        prefix = prefix.empty? ? word : "#{prefix} #{word}"
        break unless known?(prefix)
        path = prefix
      end
      path
    end

    def self.help_flag?(word)
      LONG_HELP.include?(word) || word.start_with?("-h")
    end

    def self.known?(path)
      !find(path).nil? || groups.include?(path)
    end

    def self.find(path)
      COMMANDS.find { |command| command.path == path }
    end

    def self.parent(command)
      words = command.path.split(" ")
      words[0...-1].join(" ")
    end

    def self.groups
      out = []
      COMMANDS.each do |command|
        words = command.path.split(" ")
        (1...words.size).each do |size| # mutineer:disable-line collection_method -- the block value is discarded
          out << words[0, size].join(" ")
        end
      end
      out
    end

    def self.lines
      out = []
      seen = []
      COMMANDS.each do |command|
        group = parent(command)
        if group.empty?
          out << command.path
          next
        end
        next if seen.include?(group)
        seen << group
        verbs = COMMANDS.select { |other| parent(other) == group }
          .map { |other| other.path.split(" ").last }
        out << if verbs.size == 1
          "#{group} #{verbs.first}" # mutineer:disable-line collection_method -- verbs holds one entry, so first and last agree
        else
          "#{group} {#{verbs.join(" | ")}}"
        end
      end
      out
    end

    def self.top_level
      listing(TOP_USAGE, lines)
    end

    def self.group_text(group)
      chosen = lines.select { |line| line.start_with?("#{group} ") }
      listing("usage: hprb #{group} <command> [options]", chosen)
    end

    def self.listing(usage, chosen)
      body = chosen.map { |line| "  #{line}" }.join("\n")
      "#{usage}\n\ncommands:\n#{body}\n\n#{HINT}"
    end

    def self.command_text(command)
      width = command.options.map { |flag, _| flag.size }.max
      options = command.options.map do |flag, description|
        "  #{flag.ljust(width)}  #{description}"
      end
      heading = (command.examples.size == 1) ? "example:" : "examples:"
      examples = command.examples.map { |line| "  #{line}" }
      json = command.json.split("\n").map { |line| "  #{line}" }
      [
        command.usage.join("\n"), "", command.summary, "", "options:",
        options.join("\n"), "", heading, examples.join("\n"), "", "json:",
        json.join("\n")
      ].join("\n")
    end
  end
end

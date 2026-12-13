module Hprb
  module LinearImport
    class Importer
      def initialize(runner, project:)
        @runner = runner
        @project = project
      end

      def run(actions)
        actions.each { perform(it) } # mutineer:disable-line collection_method -- the caller discards the return value
      end

      private

      def perform(action)
        fields = action.fields
        case action.kind
        when :label then hprb("label", "create", action.identifier)
        when :create, :placeholder then create(action)
        when :update then update(action.identifier, fields)
        when :parent
          hprb("issue", "update", action.identifier, "--parent",
            fields.fetch(:parent))
        when :link
          hprb("issue", "link", "add", action.identifier,
            fields.fetch(:type), fields.fetch(:target))
        when :comment then comment(action.identifier, fields.fetch(:body))
        end
      end

      def create(action)
        fields = action.fields
        args = [
          "issue", "create", "--project", @project, "--title",
          fields.fetch(:title), "--status", fields.fetch(:status)
        ]
        Array(fields[:labels]).each { args.push("--label", it) }
        made = with_file(fields.fetch(:description)) do |path|
          hprb(*args, "--description-file", path)
        end
        created = made.dig("issue", "identifier")
        unless created == action.identifier
          raise(Failure.new(
            "expected #{action.identifier} but the app created #{created}"
          ))
        end
        pr_url = fields[:pr_url]
        return if pr_url.nil?
        hprb("issue", "update", action.identifier, "--pr-url", pr_url)
      end

      def update(identifier, fields)
        args = []
        args.push("--title", fields[:title]) if fields.key?(:title)
        args.push("--status", fields[:status]) if fields.key?(:status)
        args.push("--pr-url", fields[:pr_url]) if fields.key?(:pr_url)
        Array(fields[:add_labels]).each { args.push("--add-label", it) }
        Array(fields[:remove_labels]).each do
          args.push("--remove-label", it)
        end
        if fields.key?(:description)
          with_file(fields[:description]) do |path|
            hprb("issue", "update", identifier, *args,
              "--description-file", path)
          end
        else
          hprb("issue", "update", identifier, *args)
        end
      end

      def comment(identifier, body)
        with_file(body) do |path|
          hprb("issue", "comment", "add", identifier, "--body-file", path)
        end
      end

      def with_file(text)
        Tempfile.create("import-linear") do |file|
          file.write(text)
          file.flush
          yield(file.path)
        end
      end

      def hprb(*args)
        @runner.json("hprb", "--json", *args)
      end
    end
  end
end

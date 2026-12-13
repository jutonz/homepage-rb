module Hprb
  module LinearImport
    AppIssue = Data.define(
      :number, :identifier, :title, :status, :pr_url, :description,
      :labels, :parent, :links, :comments
    )

    AppProject = Data.define(:key, :issues, :labels, :foreign) do
      def self.resolve_key(runner, key)
        found = project_keys(runner).find { it.casecmp?(key) }
        found || raise(Failure.new("Project #{key} not found"))
      end

      def self.fetch(runner, key, team:, issues:)
        imported = issues.map(&:number)
        listed = list(runner, key).sort_by { number_of(it) }
        labels = runner.json("hprb", "--json", "label", "list")
          .fetch("labels").map { it.fetch("name") }
        new(
          key:, labels:, foreign: foreign(runner, team, issues),
          issues: listed.to_h do |entry|
            number = number_of(entry)
            [number, issue(runner, entry, imported.include?(number))]
          end
        )
      end

      def self.project_keys(runner)
        runner.json("hprb", "--json", "project", "list").fetch("projects")
          .map { it.fetch("key") }
      end

      def self.list(runner, key)
        runner.json(
          "hprb", "--json", "issue", "list", "--project", key, "--all"
        ).fetch("issues")
      end

      def self.number_of(entry)
        Backlink.number_of(entry.fetch("identifier"))
      end

      def self.issue(runner, entry, detailed)
        identifier = entry.fetch("identifier")
        fields = entry.slice(*%w[title status pr_url description])
        view = detailed ? detail(runner, identifier) : {}
        AppIssue.new(
          number: number_of(entry), identifier:,
          title: fields["title"], status: fields["status"],
          pr_url: fields["pr_url"], description: fields["description"],
          labels: view.fetch("labels", []), parent: view["parent"],
          links: view.fetch("links", []).map do
            [it["type"], it.dig("issue", "identifier")]
          end,
          comments: view.fetch("comments", [])
        )
      end

      def self.detail(runner, identifier)
        view = runner.json("hprb", "--json", "issue", "view", identifier)
          .fetch("issue")
        comments = runner.json(
          "hprb", "--json", "issue", "comment", "list", identifier
        ).fetch("comments")
        view.merge("comments" => comments.map { it.fetch("body") })
      end

      def self.foreign(runner, team, issues)
        targets = issues.flat_map(&:relations)
          .flat_map { [it.source, it.target] }
          .reject { Backlink.team_of(it).casecmp?(team) }
        keys = project_keys(runner)
        found = targets.group_by { Backlink.team_of(it) }
          .flat_map do |other, identifiers|
          app_key = keys.find { it.casecmp?(other) }
          next [] if app_key.nil?
          listed = list(runner, app_key).to_h { [number_of(it), it] }
          identifiers.filter_map do |identifier|
            entry = listed[Backlink.number_of(identifier)]
            next unless entry && Backlink.owns?(
              entry["description"], identifier
            )
            [identifier, entry["identifier"]]
          end
        end
        found.to_h
      end

      def highest
        issues.keys.max || 0
      end
    end
  end
end

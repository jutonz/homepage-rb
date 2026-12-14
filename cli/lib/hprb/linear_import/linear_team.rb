module Hprb
  module LinearImport
    module LinearTeam
      BATCH = 50

      def self.fetch(runner, key)
        listed = runner.json(
          "linear", "issue", "query", "--team", key, "--limit", "all",
          "--include-archived", "--json"
        )
        identifiers = listed.map { it.fetch("identifier") }
        views = identifiers.each_slice(BATCH).flat_map do |batch|
          view(runner, batch)
        end
        views.map { LinearIssue.from_json(it) }.sort_by(&:number)
      end

      def self.view(runner, identifiers)
        runner.json(
          "linear", "issue", "view", *identifiers, "--json",
          "--no-download", "--show-resolved-threads", "--no-pager"
        )
      end
    end
  end
end

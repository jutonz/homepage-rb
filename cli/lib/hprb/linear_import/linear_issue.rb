module Hprb
  module LinearImport
    Relation = Data.define(:type, :source, :target)
    Comment = Data.define(:id, :body, :created_at)

    PULL_REQUEST = %r{\Ahttps://github\.com/[^/]+/[^/]+/pull/\d+\z}

    LinearIssue = Data.define(
      :number, :identifier, :title, :description, :url, :status, :labels,
      :parent, :relations, :comments, :pr_url, :warnings
    ) do
      def self.from_json(json)
        identifier = json.fetch("identifier")
        state = json.fetch("state")
        pulls, skipped = attachments(json["attachments"].to_a)
        new(
          number: Backlink.number_of(identifier), identifier:,
          title: json.fetch("title"), description: json["description"].to_s,
          url: json.fetch("url"),
          status: StatusMap.call(state["name"], state["type"]),
          labels: label_names(json["labels"].to_a),
          parent: json.dig("parent", "identifier"),
          relations: relations(identifier, json),
          comments: comments(json["comments"].to_a),
          pr_url: pulls.last&.fetch("url"),
          warnings: warnings(identifier, pulls, skipped)
        )
      end

      def self.attachments(list)
        pulls, skipped = list.partition { PULL_REQUEST.match?(it["url"]) }
        [pulls.sort_by { it["createdAt"].to_s }, skipped]
      end

      def self.warnings(identifier, pulls, skipped)
        found = skipped.map do
          "#{identifier} attachment is skipped: #{it["url"]}"
        end
        return found if pulls.size < 2
        ["#{identifier} has #{pulls.size} pull request attachments; " \
          "the newest is used"] + found
      end

      def self.label_names(labels)
        labels.map { it["name"].to_s.strip }.reject(&:empty?)
      end

      def self.relations(identifier, json)
        outgoing = json["relations"].to_a.map do
          Relation.new(
            type: it["type"], source: identifier,
            target: it.dig("relatedIssue", "identifier")
          )
        end
        incoming = json["inverseRelations"].to_a.map do
          Relation.new(
            type: it["type"], source: it.dig("issue", "identifier"),
            target: identifier
          )
        end
        outgoing + incoming
      end

      def self.comments(list)
        list.map do
          Comment.new(
            id: it["id"].to_s, body: it["body"].to_s,
            created_at: it["createdAt"].to_s
          )
        end.sort_by { [it.created_at, it.id] }
      end
    end
  end
end

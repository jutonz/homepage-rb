module Hprb
  module LinearImport
    Action = Data.define(:kind, :identifier, :fields)

    Plan = Data.define(:actions, :warnings, :conflicts, :offenders) do
      def self.build(team:, issues:, app:)
        PlanBuilder.new(team, issues, app).build
      end

      def stop?
        conflicts.any? || offenders.any?
      end

      def counts
        {
          created: of_kind(:create).size,
          updated: updated.size,
          placeholders: of_kind(:placeholder).size,
          labels: of_kind(:label).size,
          comments: of_kind(:comment).size,
          links: of_kind(:link).size,
          warnings: warnings.size
        }
      end

      def lines
        changed = updated
        actions.filter_map { line(it, changed) }.uniq
      end

      def summary_lines
        names = {
          created: "Issues created", updated: "Issues updated",
          placeholders: "Placeholders created", labels: "Labels created",
          comments: "Comments added", links: "Issue links added",
          warnings: "Warnings"
        }
        counts.map { |key, count| "#{names.fetch(key)}: #{count}" }
      end

      private

      def of_kind(kind)
        actions.select { it.kind == kind }
      end

      def updated
        made = of_kind(:create).map(&:identifier)
        (of_kind(:update) + of_kind(:parent)).map(&:identifier).uniq - made
      end

      def line(action, changed)
        case action.kind
        when :label then "label #{action.identifier}"
        when :create
          "create #{action.identifier} #{action.fields.fetch(:title)}"
        when :placeholder then "placeholder #{action.identifier}"
        when :update, :parent
          "update #{action.identifier}" if changed.include?(action.identifier)
        end
      end
    end

    class PlanBuilder
      TITLE_LIMIT = 255
      COMMENT_LIMIT = 10_000
      LABEL_LIMIT = 50
      PLACEHOLDER_TITLE = "Missing from Linear"
      FAMILIES = {"blocks" => :blocks, "duplicate" => :duplicate}
      LINK_TYPES = {
        blocks: "blocks", duplicate: "duplicate_of", related: "related"
      }
      VIEW_FAMILIES = {
        "blocks" => :blocks, "blocked_by" => :blocks,
        "related" => :related, "duplicate_of" => :duplicate,
        "duplicated_by" => :duplicate
      }

      def initialize(team, issues, app)
        @team = team
        @issues = issues
        @app = app
        @by_number = issues.to_h { [it.number, it] }
        @warnings = issues.flat_map(&:warnings)
      end

      def build
        conflicts = 1.upto(highest).filter_map { conflict(it) }
        actions = label_actions + issue_actions + parent_actions +
          link_actions + comment_actions
        Plan.new(
          actions:, warnings: @warnings, conflicts:, offenders:
        )
      end

      private

      def highest
        @issues.map(&:number).max.to_i
      end

      def identifier(number)
        "#{@app.key}-#{number}"
      end

      def linear_identifier(number)
        "#{@team}-#{number}"
      end

      def same_team?(linear_identifier)
        Backlink.team_of(linear_identifier).casecmp?(@team)
      end

      def placeholder_text(number)
        "#{linear_identifier(number)} does not exist in Linear."
      end

      def placeholder?(current)
        current.title == PLACEHOLDER_TITLE &&
          current.description == placeholder_text(current.number)
      end

      def owned?(current)
        Backlink.owns?(
          current.description, linear_identifier(current.number)
        ) || placeholder?(current)
      end

      def conflict(number)
        current = @app.issues[number]
        if current.nil?
          return nil unless number < @app.highest # mutineer:disable-line comparison -- an absent number is never the highest
          "#{identifier(number)} is missing, and the Project has " \
            "Issues above it"
        elsif !owned?(current)
          "#{current.identifier} is not an Issue of this import"
        end
      end

      def offenders
        found = @issues.flat_map do |issue|
          title_offenders(issue) + comment_offenders(issue)
        end
        found + label_names.filter_map do
          next if it.length <= LABEL_LIMIT
          "Label \"#{it}\" has #{it.length} characters; " \
            "the limit is #{LABEL_LIMIT}"
        end
      end

      def title_offenders(issue)
        size = issue.title.length
        return [] if size <= TITLE_LIMIT
        ["#{issue.identifier} title has #{size} characters; " \
          "the limit is #{TITLE_LIMIT}"]
      end

      def comment_offenders(issue)
        bodies(issue).filter_map do
          next if it.length <= COMMENT_LIMIT
          "#{issue.identifier} comment has #{it.length} characters; " \
            "the limit is #{COMMENT_LIMIT}"
        end
      end

      def bodies(issue)
        issue.comments.map { it.body.gsub(/\r\n?/, "\n") }
          .reject { it.strip.empty? }
      end

      def label_names
        @issues.flat_map(&:labels).uniq(&:downcase)
      end

      def spellings
        @spellings ||= begin
          owned = @app.labels.to_h { [it.downcase, it] }
          label_names.each_with_object(owned) do |name, all|
            all[name.downcase] ||= name
          end
        end
      end

      def spelled(issue)
        issue.labels.map { spellings.fetch(it.downcase) }.uniq
      end

      def label_actions
        known = @app.labels.map(&:downcase)
        label_names.reject { known.include?(it.downcase) }.map do
          Action.new(kind: :label, identifier: it, fields: {})
        end
      end

      def issue_actions
        1.upto(highest).flat_map do |number|
          current = @app.issues[number]
          issue = @by_number[number]
          if current.nil?
            [creation(number, issue)]
          elsif issue
            update(issue, current)
          else
            []
          end
        end
      end

      def creation(number, issue)
        return placeholder(number) if issue.nil?
        Action.new(
          kind: :create, identifier: identifier(number),
          fields: {
            title: issue.title, status: issue.status,
            description: description(issue), labels: spelled(issue),
            pr_url: issue.pr_url
          }
        )
      end

      def placeholder(number)
        Action.new(
          kind: :placeholder, identifier: identifier(number),
          fields: {
            title: PLACEHOLDER_TITLE, status: "cancelled",
            description: placeholder_text(number)
          }
        )
      end

      def description(issue)
        [issue.description.gsub(/\r\n?/, "\n"), Backlink.line(issue.url)]
          .reject(&:empty?).join("\n\n")
      end

      def update(issue, current)
        fields = {}
        fields[:title] = issue.title if current.title != issue.title
        fields[:status] = issue.status if current.status != issue.status
        text = description(issue)
        fields[:description] = text if current.description != text
        fields.merge!(label_changes(issue, current))
        pr_url = issue.pr_url.to_s
        fields[:pr_url] = pr_url if current.pr_url.to_s != pr_url
        return [] if fields.empty?
        [Action.new(
          kind: :update, identifier: current.identifier, fields:
        )]
      end

      def label_changes(issue, current)
        wanted = spelled(issue)
        have = current.labels
        add = wanted.reject { |name| include_label?(have, name) }
        remove = have.reject { |name| include_label?(wanted, name) }
        changes = {}
        changes[:add_labels] = add unless add.empty?
        changes[:remove_labels] = remove unless remove.empty?
        changes
      end

      def include_label?(names, name)
        names.any? { it.casecmp?(name) }
      end

      def parent_actions
        changes = @issues.filter_map do |issue|
          wanted = wanted_parent(issue)
          current = @app.issues[issue.number]&.parent
          [identifier(issue.number), wanted, current] unless wanted == current
        end
        clears = changes.reject { |_, _, current| current.nil? }
          .map { |child, _, _| parent_action(child, "") }
        sets = changes.reject { |_, wanted, _| wanted.nil? }
          .map { |child, wanted, _| parent_action(child, wanted) }
        clears + sets
      end

      def parent_action(child, parent)
        Action.new(kind: :parent, identifier: child, fields: {parent:})
      end

      def wanted_parent(issue)
        parent = issue.parent
        return nil if parent.nil?
        if same_team?(parent)
          identifier(Backlink.number_of(parent))
        else
          @warnings << "#{issue.identifier} has parent #{parent} in " \
            "another team; the parent is not set"
          nil
        end
      end

      def link_actions
        groups = @issues.flat_map(&:relations).group_by do
          [family(it), [it.source, it.target].sort]
        end
        groups.values.filter_map { link(it) }
      end

      def family(relation)
        FAMILIES.fetch(relation.type, :related)
      end

      def link(group)
        kept = group.min_by { Backlink.number_of(it.source) }
        (group - [kept]).uniq.each do
          @warnings << "#{it.source} #{it.type} #{it.target} is skipped: " \
            "#{kept.source} #{kept.type} #{kept.target} is kept"
        end
        source, target = app_identifiers(kept)
        return nil if source.nil?
        pair = [family(kept), [source, target].sort]
        return nil if existing_pairs.include?(pair)
        Action.new(
          kind: :link, identifier: source,
          fields: {type: LINK_TYPES.fetch(family(kept)), target:}
        )
      end

      def app_identifiers(relation)
        ends = [relation.source, relation.target].map do
          if same_team?(it)
            identifier(Backlink.number_of(it))
          else
            @app.foreign[it]
          end
        end
        missing = [relation.source, relation.target].zip(ends)
          .find { |_linear, app| app.nil? }
        return ends if missing.nil?
        @warnings << "#{relation.source} #{relation.type} " \
          "#{relation.target} is skipped: #{missing.first} is not in " \
          "the app"
        nil
      end

      def existing_pairs
        @existing_pairs ||= @app.issues.values.flat_map do |issue|
          issue.links.map do |type, other|
            [VIEW_FAMILIES.fetch(type), [issue.identifier, other].sort]
          end
        end
      end

      def comment_actions
        @issues.flat_map do |issue|
          existing = (@app.issues[issue.number]&.comments || []).tally
          blank_warnings(issue)
          bodies(issue).filter_map do |body|
            if existing.fetch(body, 0).positive?
              existing[body] -= 1
              nil
            else
              Action.new(
                kind: :comment, identifier: identifier(issue.number),
                fields: {body:}
              )
            end
          end
        end
      end

      def blank_warnings(issue)
        blank = issue.comments.select { it.body.strip.empty? }
        @warnings.concat(blank.map do
          "#{issue.identifier} has a blank comment; it is skipped"
        end)
      end
    end
  end
end

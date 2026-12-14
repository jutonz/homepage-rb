require "json"
require "open3"
require "optparse"
require "tempfile"

# bin/mutate loads one mutated source, then loads the specs. A require of
# a file that the mutant already defined would load the original over it.
{
  "runner" => "Runner", "backlink" => "Backlink",
  "status_map" => "StatusMap", "linear_issue" => "LinearIssue",
  "linear_team" => "LinearTeam", "app_project" => "AppProject",
  "plan" => "Plan", "importer" => "Importer", "command" => "Command"
}.each do |file, constant|
  next if Object.const_defined?("Hprb::LinearImport::#{constant}")
  require_relative "../../lib/hprb/linear_import/#{file}"
end

module FakeImportClis
  Failure = Hprb::LinearImport::Failure
  STATUSES = %w[backlog ready in_progress in_review done cancelled]
  INVERSE = {
    "blocks" => "blocked_by", "related" => "related",
    "duplicate_of" => "duplicated_by"
  }
  FAMILY = {
    "blocks" => :blocks, "blocked_by" => :blocks, "related" => :related,
    "duplicate_of" => :duplicate, "duplicated_by" => :duplicate
  }

  def self.url(identifier)
    "https://linear.app/ws/issue/#{identifier}/slug-of-title"
  end

  def self.backlink(identifier)
    "Migrated from Linear: #{url(identifier)}"
  end

  def self.comment(body, at: nil, parent: nil, resolved: nil, id: nil)
    {
      "id" => id || "c-#{body.hash}", "body" => body, "createdAt" => at,
      "parent" => parent, "resolvedAt" => resolved
    }
  end

  def self.timestamp(index)
    format("2026-01-01T00:00:%02d.000Z", index)
  end

  def self.linear_issue(number, team: "HPRB", title: "Issue #{number}",
    description: "Body #{number}", state: ["Todo", "unstarted"],
    labels: [], parent: nil, relations: [], inverse: [], comments: [],
    attachments: [], archived: false, trashed: false)
    id = "#{team}-#{number}"
    {
      "identifier" => id, "title" => title, "description" => description,
      "url" => url(id),
      "archivedAt" => archived ? "2026-02-01T00:00:00.000Z" : nil,
      "trashed" => trashed ? true : nil,
      "state" => {"name" => state[0], "type" => state[1]},
      "labels" => labels.map { {"name" => it} },
      "parent" => parent && {"identifier" => parent},
      "relations" => relations.map do |type, other|
        {"type" => type,
         "relatedIssue" => {"identifier" => other, "url" => url(other)}}
      end,
      "inverseRelations" => inverse.map do |type, other|
        {"type" => type,
         "issue" => {"identifier" => other, "url" => url(other)}}
      end,
      "comments" => comments.each_with_index.map do |entry, index|
        entry = comment(entry) if entry.is_a?(String)
        entry.merge("createdAt" => entry["createdAt"] || timestamp(index))
      end,
      "attachments" => attachments.map do |attachment_url, created_at|
        {"url" => attachment_url, "createdAt" => created_at}
      end
    }
  end

  def self.linear(number, **)
    Hprb::LinearImport::LinearIssue.from_json(linear_issue(number, **))
  end

  def self.app_issue(number, project: "HPRB", title: "Issue #{number}",
    status: "ready", pr_url: nil, description: nil, labels: [],
    parent: nil, links: [], comments: [], team: "HPRB")
    Hprb::LinearImport::AppIssue.new(
      number:, identifier: "#{project}-#{number}", title:, status:,
      pr_url:, labels:, parent:, links:, comments:,
      description: description || "Body #{number}\n\n" \
        "#{backlink("#{team}-#{number}")}"
    )
  end

  def self.app_project(issues: [], key: "HPRB", labels: [], foreign: {})
    Hprb::LinearImport::AppProject.new(
      key:, issues: issues.to_h { [it.number, it] }, labels:, foreign:
    )
  end

  class Fake
    Project = Struct.new(:counter, :issues)

    attr_reader :calls, :writes

    def initialize(teams: {}, projects: {}, labels: [], version: "0.11.1")
      @teams = teams
      @projects = projects.transform_values { Project.new(0, {}) }
      @labels = labels.dup
      @version = version
      @calls = []
      @writes = []
      @comments = {}
      @clock = 0
      @failing_write = nil
      @broken = nil
    end

    def fail_write(number)
      @failing_write = number
    end

    def break_hprb(message)
      @broken = message
    end

    def seed(project, number, title: "Issue #{number}", status: "ready",
      description: "", labels: [], pr_url: nil, parent: nil)
      store = @projects.fetch(project)
      store.counter = [store.counter, number].max
      store.issues[number] = {
        "identifier" => "#{project}-#{number}", "title" => title,
        "status" => status, "project_key" => project, "pr_url" => pr_url,
        "description" => description, "parent" => parent,
        "labels" => labels, "links" => []
      }
    end

    def bump_counter(project, number)
      @projects.fetch(project).counter = number
    end

    def add_team_issue(team, issue)
      @teams.fetch(team) << issue
    end

    def replace_team_issue(team, number, issue)
      list = @teams.fetch(team)
      list.reject! { it["identifier"] == "#{team}-#{number}" }
      list << issue
    end

    def issue(identifier)
      find(identifier)
    end

    def issues(project)
      @projects.fetch(project).issues.values
    end

    def comment_bodies(identifier)
      @comments.fetch(identifier, []).map { it["body"] }
    end

    def comment_via(identifier)
      @comments.fetch(identifier, []).map { it["via"] }
    end

    def label_names
      @labels.dup
    end

    def state
      [@projects.transform_values { [it.counter, it.issues] }, @comments,
        @labels].inspect
    end

    def json(*argv)
      @calls << argv
      command, *rest = argv
      case command
      when "linear" then linear(rest)
      when "hprb"
        raise(Failure.new("hprb failed: #{@broken}")) if @broken
        hprb(rest)
      else raise(Failure.new("#{command} failed: not found"))
      end
    end

    def writes_of(kind)
      @writes.select { it.drop(2).first(kind.size) == kind }
    end

    private

    def linear(argv)
      case argv
      in ["issue", "query", "--team", team, *]
        issues = @teams.find { |key, _| key.casecmp?(team) }&.last
        issues or raise(Failure.new(
          "linear failed: ✗ Failed to query issues: Team not found: #{team}"
        ))
        issues.map { {"identifier" => it["identifier"]} }
      in ["issue", "view", *rest]
        ids = rest.take_while { !it.start_with?("--") }
        found = ids.map { |id| linear_find(id) }
        (found.size == 1) ? found.first : found
      end
    end

    def linear_find(identifier)
      @teams.values.flatten.find { it["identifier"] == identifier } or
        raise(Failure.new("linear failed: not found #{identifier}"))
    end

    def hprb(argv)
      argv = argv.drop(1) if argv.first == "--json"
      case argv
      in ["--version"] then {"version" => @version}
      in ["project", "list"]
        {"projects" => @projects.keys.map { {"key" => it, "name" => it} }}
      in ["label", "list"]
        {"labels" => @labels.map { {"name" => it} }}
      in ["issue", "list", "--project", key, "--all"]
        {"issues" => project(key).issues.values.map { list_entry(it) }}
      in ["issue", "view", identifier]
        {"issue" => view(find(identifier))}
      in ["issue", "comment", "list", identifier]
        find(identifier)
        {"comments" => @comments.fetch(identifier, [])}
      else write(argv)
      end
    end

    def write(argv)
      @writes << ["hprb", "--json", *argv]
      if @failing_write == @writes.size
        raise(Failure.new("hprb failed: the server refused the write"))
      end
      case argv
      in ["issue", "create", *options] then create(options)
      in ["issue", "update", identifier, *options]
        update(identifier, options)
      in ["issue", "comment", "add", identifier, "--body-file", path]
        add_comment(identifier, File.read(path))
      in ["issue", "link", "add", source, type, target]
        add_link(source, type, target)
      in ["label", "create", name] then create_label(name)
      end
    end

    def project(key)
      @projects[key] or raise(Failure.new(
        "hprb failed: hprb: Project not found (HTTP 404)"
      ))
    end

    def find(identifier)
      key, number = identifier.split("-")
      project(key).issues[number.to_i] or raise(Failure.new(
        "hprb failed: hprb: Issue not found (HTTP 404)"
      ))
    end

    def options(args)
      out = Hash.new { |hash, key| hash[key] = [] }
      args.each_slice(2) { |flag, value| out[flag] << value }
      out
    end

    def refuse(message)
      raise(Failure.new("hprb failed: hprb: #{message} (HTTP 422)"))
    end

    def owner_label(name)
      @labels.find { it.casecmp?(name) } or refuse("unknown label #{name}")
    end

    def create(args)
      given = options(args)
      store = project(given["--project"].first)
      title = given["--title"].first
      status = given["--status"].first || "backlog"
      refuse("title too long") if title.length > 255
      refuse("bad status") unless STATUSES.include?(status)
      file = given["--description-file"].first
      store.counter += 1
      store.issues[store.counter] = {
        "identifier" => "#{given["--project"].first}-#{store.counter}",
        "title" => title, "status" => status,
        "project_key" => given["--project"].first, "pr_url" => nil,
        "description" => file ? File.read(file).gsub(/\r\n?/, "\n") : "",
        "parent" => nil,
        "labels" => given["--label"].map { owner_label(it) }, "links" => []
      }
      {"issue" => view(store.issues[store.counter])}
    end

    def update(identifier, args)
      record = find(identifier)
      given = options(args)
      record["title"] = given["--title"].first if given.key?("--title")
      record["status"] = given["--status"].first if given.key?("--status")
      if given.key?("--pr-url")
        record["pr_url"] = given["--pr-url"].first.then do
          it.empty? ? nil : it
        end
      end
      file = given["--description-file"].first
      record["description"] = File.read(file).gsub(/\r\n?/, "\n") if file
      assign_parent(record, given["--parent"].first) if given["--parent"].any?
      given["--add-label"].each do |name|
        record["labels"] |= [owner_label(name)]
      end
      given["--remove-label"].each do |name|
        record["labels"].reject! { it.casecmp?(name) }
      end
      {"issue" => view(record)}
    end

    def assign_parent(record, parent)
      if parent.empty?
        record["parent"] = nil
      else
        refuse("parent must share the Project") unless
          find(parent)["project_key"] == record["project_key"]
        refuse("parent cannot be a Sub-issue") if descends?(parent, record)
        record["parent"] = parent
      end
    end

    def descends?(identifier, ancestor)
      return false if identifier.nil?
      return true if identifier == ancestor["identifier"]
      descends?(find(identifier)["parent"], ancestor)
    end

    def add_comment(identifier, body)
      find(identifier)
      body = body.gsub(/\r\n?/, "\n")
      refuse("body is blank") if body.strip.empty?
      refuse("body is too long") if body.length > 25_000
      @clock += 1
      comment = {
        "id" => @clock, "body" => body, "created_at" => "t#{@clock}",
        "updated_at" => "t#{@clock}", "via" => "linear-import"
      }
      (@comments[identifier] ||= []) << comment
      {"comment" => comment}
    end

    def add_link(source, type, target)
      from = find(source)
      to = find(target)
      family = FAMILY.fetch(type)
      taken = from["links"].any? do
        FAMILY.fetch(it["type"]) == family &&
          it["issue"]["identifier"] == target
      end
      refuse("link already exists") if taken
      from["links"] << link_entry(type, to)
      to["links"] << link_entry(INVERSE.fetch(type), from)
      {"link" => link_entry(type, to)}
    end

    def link_entry(type, record)
      {"type" => type, "issue" => list_entry(record).slice(
        "identifier", "title", "status"
      )}
    end

    def create_label(name)
      refuse("label taken") if @labels.any? { it.casecmp?(name) }
      @labels << name
      {"label" => {"name" => name}}
    end

    def list_entry(record)
      record.slice(
        "identifier", "title", "status", "project_key", "pr_url",
        "description"
      )
    end

    def view(record)
      list_entry(record).merge(
        "parent" => record["parent"], "labels" => record["labels"],
        "links" => record["links"]
      )
    end
  end
end

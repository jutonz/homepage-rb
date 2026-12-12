require "json"
require "securerandom"
require "sqlite3"

data, path, copies = ARGV[0], ARGV[1], Integer(ARGV.fetch(2, "1"))
File.delete(path) if File.exist?(path)
File.open(path, File::CREAT | File::WRONLY, 0o600) {}
db = SQLite3::Database.new(path)
db.busy_timeout = 5000
db.execute("PRAGMA journal_mode=WAL")
db.execute("PRAGMA foreign_keys=ON")
db.execute_batch(File.read(File.join(__dir__, "schema.sql")))
db.execute("PRAGMA user_version=1")

read = ->(name) { JSON.parse(File.read(File.join(data, name))) }
projects = read.("projects.json")["projects"]
issues = read.("issues.json")["issues"]
labels = read.("labels.json")["labels"]

LINK_ROWS = {
  "blocks" => ["Blocks", false], "blocked_by" => ["Blocks", true],
  "related" => ["Related", false],
  "duplicate_of" => ["Duplicate", false],
  "duplicated_by" => ["Duplicate", true]
}.freeze

db.transaction(:immediate) do
  copies.times do |copy|
    project_ids = projects.to_h do |project|
      key = copy.zero? ? project["key"] : "#{project["key"]}#{copy}"
      db.execute(
        "INSERT INTO projects (key, name) VALUES (?, ?)",
        [key, "#{project["name"]} #{copy}"]
      )
      [project["key"], db.last_insert_row_id]
    end
    labels.each do |label|
      db.execute("INSERT OR IGNORE INTO labels (name) VALUES (?)", [label["name"]])
    end
    issue_ids = {}
    issues.reverse_each.with_index do |issue, index|
      _, number = issue["identifier"].split("-")
      db.execute(<<~SQL, [
        INSERT INTO issues (server_id, project_id, number, title, status,
          pr_url, description, created_at, base)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      SQL
        copy * 100_000 + index + 1, project_ids.fetch(issue["project_key"]),
        Integer(number), issue["title"], issue["status"], issue["pr_url"],
        issue["description"], format("2026-12-%02dT00:00:00Z", 1 + index % 28),
        JSON.generate(issue)
      ])
      issue_ids[issue["identifier"]] = db.last_insert_row_id
    end
    issues.each do |issue|
      parent = issue["parent"]
      next if parent.nil?
      db.execute(
        "UPDATE issues SET parent_id = ? WHERE id = ?",
        [issue_ids.fetch(parent), issue_ids.fetch(issue["identifier"])]
      )
    end
    issues.each do |issue|
      this = issue_ids.fetch(issue["identifier"])
      view = read.("view/#{issue["identifier"]}.json")["issue"]
      view["links"].each do |link|
        type, flip = LINK_ROWS.fetch(link["type"])
        other = issue_ids.fetch(link["issue"]["identifier"])
        source, target = flip ? [other, this] : [this, other]
        db.execute(<<~SQL, [source, target, type])
          INSERT OR IGNORE INTO issue_links
            (source_issue_id, target_issue_id, link_type)
          VALUES (?, ?, ?)
        SQL
      end
      comments = read.("comments/#{issue["identifier"]}.json")["comments"]
      comments.each do |comment|
        db.execute(<<~SQL, [
          INSERT INTO comments
            (server_id, issue_id, body, via, created_at, updated_at)
          VALUES (?, ?, ?, ?, ?, ?)
        SQL
          copy * 100_000 + comment["id"], this, comment["body"],
          comment["via"], comment["created_at"], comment["updated_at"]
        ])
      end
    end
  end
end

db.execute("PRAGMA wal_checkpoint(TRUNCATE)")
db.execute("VACUUM")
counts = %w[projects labels issues issue_links comments].to_h do |table|
  [table, db.get_first_value("SELECT count(*) FROM #{table}")]
end
db.close
puts "#{counts} file=#{File.size(path)} bytes mode=#{format("%o", File.stat(path).mode & 0o777)}"

require "sqlite3"

MIGRATIONS = [
  "CREATE TABLE projects (id INTEGER PRIMARY KEY, key TEXT NOT NULL);
   CREATE TABLE issues (id INTEGER PRIMARY KEY, title TEXT NOT NULL);",
  "ALTER TABLE issues ADD COLUMN pr_url TEXT;",
  "CREATE TABLE comments (id INTEGER PRIMARY KEY, body TEXT NOT NULL);"
].freeze

class TooNew < StandardError; end

def open_db(path, target)
  db = SQLite3::Database.new(path)
  db.execute("PRAGMA busy_timeout=5000")
  db.execute("PRAGMA journal_mode=WAL")
  db.execute("PRAGMA foreign_keys=ON")
  version = db.get_first_value("PRAGMA user_version")
  raise TooNew, "database is v#{version}, CLI knows v#{target}" if version > target
  if version < target
    db.execute("BEGIN IMMEDIATE")
    begin
      version = db.get_first_value("PRAGMA user_version")
      raise TooNew if version > target
      MIGRATIONS[version...target].each { db.execute_batch(_1) }
      db.execute("PRAGMA user_version=#{target}")
      db.execute("COMMIT")
      File.open(File.join(File.dirname(path), "ran-#{Process.pid}"), "w") {}
    rescue
      db.execute("ROLLBACK")
      raise
    end
  end
  db.execute("INSERT INTO projects (key) VALUES ('P#{Process.pid}')")
  db
end

dir, procs, rounds = ARGV[0], Integer(ARGV[1]), Integer(ARGV[2])
bad = 0
rounds.times do |r|
  path = File.join(dir, "m-#{r}.sqlite3")
  Dir[File.join(dir, "ran-*")].each { File.unlink(_1) }
  open_db(path, 1).close
  Dir[File.join(dir, "ran-*")].each { File.unlink(_1) }
  pids = procs.times.map do |i|
    fork do
      db = open_db(path, i.even? ? 3 : 1)
      db.close
      exit!(0)
    rescue TooNew
      exit!(3)
    rescue => e
      warn("#{e.class}: #{e.message}")
      exit!(1)
    end
  end
  codes = pids.map { Process.wait(_1); $?.exitstatus }.tally
  ran = Dir[File.join(dir, "ran-*")].size
  db = SQLite3::Database.new(path)
  v = db.get_first_value("PRAGMA user_version")
  bad += 1 unless ran == 1 && v == 3 && !codes.key?(1)
  puts "round #{r}: codes=#{codes} migrations_run=#{ran} user_version=#{v}" if r < 3 || codes.key?(1)
end
puts "bad rounds: #{bad}/#{rounds}"

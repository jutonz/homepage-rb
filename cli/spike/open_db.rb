require "sqlite3"

MIGRATIONS = [
  "CREATE TABLE projects (id INTEGER PRIMARY KEY, key TEXT NOT NULL); CREATE TABLE issues (id INTEGER PRIMARY KEY, title TEXT NOT NULL);",
  "ALTER TABLE issues ADD COLUMN pr_url TEXT;",
  "CREATE TABLE comments (id INTEGER PRIMARY KEY, body TEXT NOT NULL);"
]

path = ARGV[0]
target = ARGV[1].to_i
use_lock = ARGV[2] == "lock"
lock = nil
if use_lock
  lock = File.open(path + ".lock", File::RDWR | File::CREAT, 0o600)
  lock.flock(File::LOCK_EX)
end
db = SQLite3::Database.new(path)
db.execute("PRAGMA busy_timeout=5000")
mode = db.get_first_value("PRAGMA journal_mode")
db.execute("PRAGMA journal_mode=WAL") if mode != "wal"
version = db.get_first_value("PRAGMA user_version")
if version > target
  STDERR.puts("too new: #{version}")
  exit(3)
end
if version < target
  db.execute("BEGIN IMMEDIATE")
  version = db.get_first_value("PRAGMA user_version")
  i = version
  while i < target
    db.execute_batch(MIGRATIONS[i])
    i += 1
  end
  db.execute("PRAGMA user_version=#{target}")
  db.execute("COMMIT")
  STDERR.puts("migrated")
end
lock.flock(File::LOCK_UN) if lock
db.execute("INSERT INTO projects (key) VALUES (?)", ["P"])
puts db.get_first_value("SELECT count(*) FROM projects")
db.close

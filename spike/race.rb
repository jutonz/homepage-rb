require "sqlite3"

SCHEMA = <<~SQL
  CREATE TABLE projects (id INTEGER PRIMARY KEY, key TEXT);
  CREATE TABLE issues (id INTEGER PRIMARY KEY, title TEXT);
SQL

def naive(path)
  db = SQLite3::Database.new(path)
  db.execute("PRAGMA journal_mode=WAL")
  db.execute_batch(SCHEMA)
  db.execute("PRAGMA user_version=1")
  db.close
end

def timeout_first(path)
  db = SQLite3::Database.new(path)
  db.extended_result_codes = true
  db.busy_timeout = 5000
  $step = "wal"
  db.execute("PRAGMA journal_mode=WAL")
  $step = "begin"
  db.transaction(:immediate) do
    if db.get_first_value("PRAGMA user_version") == 0
      $step = "schema"
      db.execute_batch(SCHEMA)
      db.execute("PRAGMA user_version=1")
    end
    $step = "commit"
  end
  db.close
end

def flock(path)
  File.open("#{path}.lock", File::RDWR | File::CREAT, 0o600) do |lock|
    lock.flock(File::LOCK_EX)
    db = SQLite3::Database.new(path)
    db.busy_timeout = 5000
    db.execute("PRAGMA journal_mode=WAL")
    if db.get_first_value("PRAGMA user_version") == 0
      db.transaction(:immediate) do
        db.execute_batch(SCHEMA)
        db.execute("PRAGMA user_version=1")
      end
    end
    lock.flock(File::LOCK_UN)
    db.get_first_value("SELECT count(*) FROM issues")
    db.close
  end
end

def rename(path)
  unless File.exist?(path)
    tmp = "#{path}.#{Process.pid}.tmp"
    db = SQLite3::Database.new(tmp)
    db.execute("PRAGMA journal_mode=WAL")
    db.transaction(:immediate) do
      db.execute_batch(SCHEMA)
      db.execute("PRAGMA user_version=1")
    end
    db.close
    begin
      File.link(tmp, path)
    rescue Errno::EEXIST
    end
    File.unlink(tmp)
  end
  db = SQLite3::Database.new(path)
  db.busy_timeout = 5000
  db.get_first_value("SELECT count(*) FROM issues")
  db.close
end

mode, procs, rounds = ARGV[0], Integer(ARGV[1]), Integer(ARGV[2])
dir = ARGV[3]
fails = Hash.new(0)
rounds.times do |r|
  path = File.join(dir, "#{mode}-#{r}.sqlite3")
  pids = procs.times.map do
    fork do
      send(mode, path)
      exit!(0)
    rescue => e
      warn("#{e.class}: #{e.message}") if ENV["V"]
      File.write(File.join(dir, "err-#{Process.pid}"), "#{$step} code=#{e.code rescue nil} #{e.class}: #{e.message}")
      exit!(1)
    end
  end
  pids.each { |pid| Process.wait(pid); fails[r] += 1 unless $?.success? }
end
errs = Dir[File.join(dir, "err-*")].map { File.read(_1) }.tally
puts "#{mode} procs=#{procs} rounds=#{rounds} failed_rounds=#{fails.size} failed_procs=#{fails.values.sum} #{errs}"
puts "sqlite #{SQLite3::SQLITE_VERSION}"

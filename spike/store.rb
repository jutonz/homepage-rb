require "sqlite3"

class Store
  class TooNew < StandardError; end

  MIGRATIONS = [File.read(File.join(__dir__, "schema.sql"))].freeze

  def self.open(path)
    make_dir(File.dirname(path))
    File.open("#{path}.lock", File::RDWR | File::CREAT, 0o600) do |lock|
      lock.flock(File::LOCK_EX)
      File.open(path, File::CREAT | File::WRONLY, 0o600) {}
      db = connect(path)
      migrate(db, path)
      db
    end
  end

  def self.connect(path)
    db = SQLite3::Database.new(path)
    db.busy_timeout = 5000
    db.execute("PRAGMA journal_mode=WAL")
    db.execute("PRAGMA foreign_keys=ON")
    db
  end

  def self.migrate(db, path)
    version = db.get_first_value("PRAGMA user_version")
    if version > MIGRATIONS.size
      raise(TooNew, "#{path} needs a newer hprb (schema #{version})")
    end
    return if version == MIGRATIONS.size
    db.transaction(:immediate) do
      MIGRATIONS[version..].each { |sql| db.execute_batch(sql) }
      db.execute("PRAGMA user_version=#{MIGRATIONS.size}")
    end
  end

  def self.make_dir(dir)
    return if File.directory?(dir)
    make_dir(File.dirname(dir))
    Dir.mkdir(dir, 0o700)
  end
end

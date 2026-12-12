require "sqlite3"
mode, procs, rounds, dir = ARGV[0], ARGV[1].to_i, ARGV[2].to_i, ARGV[3]
errs = Hash.new(0)
rounds.times do |r|
  path = File.join(dir, "d-#{r}.sqlite3")
  pids = procs.times.map do
    fork do
      db = SQLite3::Database.new(path)
      db.extended_result_codes = true
      db.busy_timeout = 5000
      db.execute("PRAGMA journal_mode=WAL")
      if mode == "deferred"
        db.transaction(:deferred) do
          if db.get_first_value("PRAGMA user_version") == 0
            db.execute("CREATE TABLE IF NOT EXISTS t (a)")
            db.execute("PRAGMA user_version=1")
          end
        end
      else
        db.execute("CREATE TABLE IF NOT EXISTS t (a)")
      end
      exit!(0)
    rescue => e
      File.write(File.join(dir, "e-#{Process.pid}"), "code=#{e.code} #{e.message.lines.first.strip}")
      exit!(1)
    end
  end
  pids.each { Process.wait(_1) }
end
puts "#{mode} procs=#{procs} rounds=#{rounds} #{Dir[File.join(dir, "e-*")].map { File.read(_1) }.tally}"

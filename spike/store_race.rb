require_relative "store"

dir, procs, rounds = ARGV[0], Integer(ARGV[1]), Integer(ARGV[2])
failures = Hash.new(0)
rounds.times do |round|
  path = File.join(dir, "r#{round}", "hprb.sqlite3")
  pids = procs.times.map do
    fork do
      db = Store.open(path)
      db.transaction(:immediate) do
        db.execute("INSERT INTO meta (key, value) VALUES (?, 'x')", [Process.pid.to_s])
      end
      db.close
      exit!(0)
    rescue => error
      File.write(File.join(dir, "err-#{Process.pid}"), "#{error.class}: #{error.message}")
      exit!(1)
    end
  end
  pids.each { |pid| Process.wait(pid) }
  db = SQLite3::Database.new(path)
  rows = db.get_first_value("SELECT count(*) FROM meta")
  failures[:rows] += 1 unless rows == procs
  db.close
end
errors = Dir[File.join(dir, "err-*")].map { |file| File.read(file) }.tally
puts "Store.open procs=#{procs} rounds=#{rounds} short_rounds=#{failures[:rows]} errors=#{errors}"

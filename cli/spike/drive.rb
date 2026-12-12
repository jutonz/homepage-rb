bin, mode, procs, rounds, dir, scenario = ARGV[0], ARGV[1], ARGV[2].to_i, ARGV[3].to_i, ARGV[4], ARGV[5]
bad_rounds = 0
errors = Hash.new(0)
migrations = Hash.new(0)
rounds.times do |r|
  path = File.join(dir, "#{mode}-#{scenario}-#{r}.sqlite3")
  if scenario == "upgrade"
    system(bin, path, "1", mode, out: File::NULL, err: File::NULL) or abort("seed failed")
  end
  outs = procs.times.map do |i|
    target = scenario == "upgrade" ? (i.even? ? 3 : 1) : 3
    rd, wr = IO.pipe
    pid = spawn(bin, path, target.to_s, mode, out: File::NULL, err: wr)
    wr.close
    [pid, rd, target]
  end
  failed = false
  ran = 0
  outs.each do |pid, rd, target|
    Process.wait(pid)
    err = rd.read
    ran += 1 if err.include?("migrated")
    code = $?.exitstatus
    next if code == 0 || (code == 3 && target == 1)
    failed = true
    errors[err.lines.grep_v(/migrated/).first.to_s.strip[0, 80]] += 1
  end
  migrations[ran] += 1
  bad_rounds += 1 if failed || ran != 1
end
puts "#{mode} #{scenario} procs=#{procs} rounds=#{rounds} bad_rounds=#{bad_rounds} migration_runs_per_round=#{migrations} errors=#{errors}"

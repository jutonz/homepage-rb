require "etc"
require "fileutils"
require "json"
require "open3"
require "pty"
require "io/console"
require "socket"
require "tmpdir"
require_relative "certs"
require_relative "host"
require_relative "../lib/hprb/help"
require_relative "stub_server"

ROOT = File.expand_path("..", __dir__)
NATIVE = ARGV.fetch(0, File.join(ROOT, "build", "hprb"))
RUBY = ["ruby", File.join(ROOT, "exe", "hprb.rb")]
CONFIG = ".config/hprb/config.json"
XDG_CONFIG = "xdg/hprb/config.json"
PTY_DEADLINE = 10
def help_text(path)
  "#{Hprb::Help.text(path)}\n"
end

def usage_text(path)
  "#{Hprb::Help.usage(path)}\n"
end

UPDATE_USAGE = usage_text("issue update")
ISSUE_DELETE_USAGE = usage_text("issue delete")
CREATE_USAGE = usage_text("issue create")
COMMENT_DELETE_USAGE = usage_text("issue comment delete")
COMMENT_EDIT_USAGE = usage_text("issue comment edit")
COMMENT_ADD_USAGE = usage_text("issue comment add")
CREATED_URL_LINE = "URL: #{Parity::StubServer::CREATED_URL}\n"
UPDATED_URL_LINE = "URL: #{Parity::StubServer::ISSUE["url"]}\n"
BARE_URL_LINE = "URL: #{Parity::StubServer::BARE_ISSUE["url"]}\n"
LINK_ADD_USAGE = usage_text("issue link add")

def closed_port
  server = TCPServer.new("127.0.0.1", 0)
  port = server.addr[1]
  server.close
  port
end

def fill(value, places)
  places.reduce(value) { |text, (key, to)| text.gsub(key, to) }
end

def seed(home, kase, places)
  files = kase.fetch(:files, {}).dup
  files[CONFIG] = kase[:config] if kase[:config]
  files.each do |relative, text|
    path = File.join(home, relative)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, fill(text, places))
    File.chmod(kase[:config_mode], path) if kase[:config_mode]
  end
end

def snapshot(home)
  entries = Dir.glob("**/*", File::FNM_DOTMATCH, base: home).sort
  entries.reject { |name| File.basename(name) == "." }.to_h do |name|
    path = File.join(home, name)
    mode = File.stat(path).mode & 0o777
    [name, File.file?(path) ? [mode, read_or_note(path)] : [mode]]
  end
end

def read_or_note(path)
  File.read(path)
rescue SystemCallError => error
  error.class.name
end

def spawn_env(home, kase, places)
  env = {"HOME" => home, "PATH" => ENV.fetch("PATH")}
  env["SSL_CERT_FILE"] = places["%CA%"] if kase[:trust]
  kase.fetch(:env, {}).each { |key, value| env[key] = fill(value, places) }
  kase.fetch(:unset, []).each { |key| env.delete(key) }
  env
end

def run(command, home, kase, places, servers)
  FileUtils.rm_rf(home)
  FileUtils.mkdir_p(home)
  seed(home, kase, places)
  servers.each { |server| server.requests.clear }
  args = kase[:args].map { |arg| fill(arg, places) }
  out, err, status = Open3.capture3(
    spawn_env(home, kase, places), *command, *args,
    stdin_data: kase.fetch(:stdin, ""), unsetenv_others: true, chdir: home
  )
  {
    stdout: out, stderr: err, status: status.exitstatus,
    files: snapshot(home),
    requests: servers.flat_map(&:requests)
  }
end

def read_until(master, text, transcript, deadline)
  until transcript.include?(text)
    left = deadline - Time.now
    return false unless left > 0 && IO.select([master], nil, nil, left)
    begin
      transcript << master.read_nonblock(4096)
    rescue IO::WaitReadable
      next
    rescue Errno::EIO, EOFError
      return false
    end
  end
  true
end

def wait_for(deadline)
  until yield
    return false if Time.now > deadline
    sleep(0.01)
  end
  true
end

def wait_exit(pid, deadline)
  status = nil
  wait_for(deadline) { status = Process.wait2(pid, Process::WNOHANG)&.last }
  status
end

def drain(master, transcript)
  transcript << master.read_nonblock(4096)
rescue IO::WaitReadable, Errno::EIO
  nil
end

def converse(master, slave, pid, kase, transcript)
  deadline = Time.now + PTY_DEADLINE
  unless read_until(master, "API token: ", transcript, deadline)
    return "timeout: no prompt"
  end
  return "timeout: echo stayed on" unless wait_for(deadline) { !slave.echo? }
  master.write(kase[:typed])
  status = wait_exit(pid, deadline)
  return "timeout: no exit" unless status
  drain(master, transcript)
  status
end

def pty_run(command, home, kase, places, servers)
  FileUtils.rm_rf(home)
  FileUtils.mkdir_p(home)
  servers.each { |server| server.requests.clear }
  args = kase[:args].map { |arg| fill(arg, places) }
  master, slave = PTY.open
  pid = Process.spawn(
    spawn_env(home, kase, places), *command, *args,
    in: slave, out: slave, err: slave, chdir: home, unsetenv_others: true
  )
  transcript = +""
  outcome = converse(master, slave, pid, kase, transcript)
  if outcome.is_a?(String)
    Process.kill("KILL", pid)
    Process.wait(pid)
  end
  {
    transcript:, status: outcome.is_a?(String) ? outcome : outcome.exitstatus,
    files: snapshot(home), requests: servers.flat_map(&:requests)
  }
ensure
  master&.close
  slave&.close
end

def pin_problems(kase, result, places)
  problems = []
  want = kase.fetch(:status)
  if result[:status] != want
    problems << "status #{result[:status].inspect}, pinned #{want}"
  end
  kase.fetch(:modes, {}).each do |path, mode|
    got = result[:files][path]&.first
    problems << "mode of #{path} #{got.inspect}, pinned #{mode}" if got != mode
  end
  if kase[:stdout] && result[:stdout] != fill(kase[:stdout], places)
    problems << "stdout #{result[:stdout].inspect}, pinned"
  end
  if kase[:stderr] && result[:stderr] != fill(kase[:stderr], places)
    problems << "stderr #{result[:stderr].inspect}, pinned"
  end
  problems
end

def cases(urls)
  h = urls[:http]
  s = urls[:https]
  dead = urls[:dead]
  no_route = Parity::Host.no_route_url(Etc.uname[:sysname])
  good = "good-token\n"
  old = "{\"url\":\"x\",\"api_token\":\"old\"}\n"
  saved = lambda do |url, token|
    JSON.generate({"url" => url, "api_token" => token})
  end
  g = saved.call(h, "good-token")
  uploaded_a_jpg = (0..10).map { |k|
    "\rUploading a.jpg: #{k * 10}% (0.0 / 0.0 MB)"
  }.join + "\n"
  written = {CONFIG => 0o600}
  kept = {CONFIG => 0o640}
  xdg = {XDG_CONFIG => 0o600}
  cannot_read = "hprb: cannot read %HOME%/#{CONFIG} (Errno::EACCES)\n"
  no_home = "hprb: HOME is not set\n"
  ([
    {name: "version", args: ["--version"], status: 0},
    {name: "version json", args: ["--json", "--version"], status: 0},
    {name: "version wins", args: ["--version", "login"], status: 0},
    {name: "no command", args: [], status: 2,
     stderr: "hprb: #{help_text("")}"},
    {name: "help", args: ["--help"], status: 0, stdout: help_text("")},
    {name: "help short", args: ["-h"], status: 0, stdout: help_text("")},
    {name: "missing url value", args: ["login", "--url"], status: 2},
    {name: "extra argument", args: ["login", "extra"], stdin: good,
     status: 2},
    {name: "whoami extra argument", args: ["whoami", "extra"], status: 2},
    {name: "unknown command", args: ["frob"], status: 2},
    {name: "unknown flag", args: ["login", "--nope"], status: 2},
    {name: "unknown global flag", args: ["--nope", "login"], status: 2},
    {name: "login ok", args: ["login", "--url", h], stdin: good, status: 0,
     modes: written},
    {name: "login json", args: ["--json", "login", "--url", h], stdin: good,
     status: 0, modes: written},
    {name: "login json after", args: ["login", "--json", "--url", h],
     stdin: good, status: 0, modes: written},
    {name: "login trims token", args: ["login", "--url", h],
     stdin: "  good-token \t\r\nignored\n", status: 0, modes: written},
    {name: "login replaces 0644 file", args: ["login", "--url", h],
     stdin: good, config: old, config_mode: 0o644, status: 0,
     modes: written},
    {name: "login bad token", args: ["login", "--url", h], stdin: "bad\n",
     status: 1},
    {name: "login empty token", args: ["login", "--url", h], stdin: "",
     status: 1},
    {name: "login blank token", args: ["login", "--url", h],
     stdin: "  \n", status: 1},
    {name: "login 500", args: ["login", "--url", h], stdin: "boom-token\n",
     status: 1},
    {name: "login redirect", args: ["login", "--url", h],
     stdin: "redirect-token\n", status: 1},
    {name: "login error not string", args: ["login", "--url", h],
     stdin: "number-token\n", status: 1},
    {name: "login non-json", args: ["login", "--url", h],
     stdin: "html-token\n", status: 1},
    {name: "login json array", args: ["login", "--url", h],
     stdin: "array-token\n", status: 1},
    {name: "login 300 object", args: ["login", "--url", h],
     stdin: "multiple-token\n", status: 1},
    {name: "login failed array", args: ["login", "--url", h],
     stdin: "failed-array-token\n", status: 1},
    {name: "login 204 empty", args: ["login", "--url", h],
     stdin: "empty-token\n", status: 1},
    {name: "login reset", args: ["login", "--url", h],
     stdin: "reset-token\n", status: 1,
     stderr: "hprb: cannot reach #{h}: connection lost\n"},
    {name: "login refused", args: ["login", "--url", dead], stdin: good,
     status: 1},
    {name: "login unknown host",
     args: ["login", "--url", "http://hprb-nonexistent.invalid"],
     stdin: good, status: 1},
    {name: "login ipv6", args: ["login", "--url", urls[:http6]],
     stdin: good, status: 0, modes: written},
    {name: "login ignores proxy variables",
     args: ["login", "--url", "http://hprb-nonexistent.invalid"],
     stdin: good, status: 1,
     env: {"http_proxy" => h, "HTTP_PROXY" => h, "https_proxy" => h,
           "HTTPS_PROXY" => h},
     stderr: "hprb: cannot reach http://hprb-nonexistent.invalid: " \
       "host not found\n"},
    {name: "login no route", args: ["login", "--url", no_route],
     stdin: good, status: 1,
     stderr: "hprb: cannot reach #{no_route}: no route to host\n"},
    {name: "login bad url with HOME unset",
     args: ["login", "--url", "nope"], stdin: good, unset: ["HOME"],
     status: 2, stderr: "hprb: invalid URL: nope\n"},
    {name: "login bad url", args: ["login", "--url", "nope"], stdin: good,
     status: 2},
    {name: "login bad url no token", args: ["login", "--url", "nope"],
     status: 2},
    {name: "login non-http url", args: ["login", "--url", "ftp://x.test"],
     status: 2},
    {name: "login bad HPRB_URL", args: ["login"],
     env: {"HPRB_URL" => "nope"}, status: 2},
    {name: "login HPRB_URL", args: ["login"], stdin: good,
     env: {"HPRB_URL" => h}, status: 0, modes: written},
    {name: "login url flag beats HPRB_URL", args: ["login", "--url", h],
     stdin: good, env: {"HPRB_URL" => dead}, status: 0, modes: written},
    {name: "login file url", args: ["login"], stdin: good,
     config: saved.call(h, "old"), status: 0, modes: written},
    {name: "login ignores HPRB_API_TOKEN", args: ["login", "--url", h],
     env: {"HPRB_API_TOKEN" => "good-token"}, status: 1},
    {name: "login tls trusted", args: ["login", "--url", s], stdin: good,
     trust: true, status: 0, modes: written},
    {name: "login tls untrusted", args: ["login", "--url", s],
     stdin: good, status: 1},
    {name: "login tls user file missing", args: ["login", "--url", s],
     stdin: good, env: {"SSL_CERT_FILE" => "/nonexistent.pem"}, status: 1},
    {name: "login tls user dir", args: ["login", "--url", s], stdin: good,
     env: {"SSL_CERT_DIR" => "%CERTS%"}, status: 0, modes: written},
    {name: "login keeps old file on 401", args: ["login", "--url", h],
     stdin: "bad\n", config: old, config_mode: 0o640, status: 1,
     modes: kept},
    {name: "login keeps old file on refused", args: ["login", "--url", dead],
     stdin: good, config: old, config_mode: 0o640, status: 1, modes: kept},
    {name: "login config not json", args: ["login", "--url", h],
     stdin: good, config: "{nope", status: 1},
    {name: "login unwritable config", args: ["login", "--url", h],
     stdin: good, files: {".config" => "in the way"}, status: 1},
    {name: "login xdg absolute", args: ["login", "--url", h], stdin: good,
     env: {"XDG_CONFIG_HOME" => "%HOME%/xdg"}, status: 0, modes: xdg},
    {name: "login xdg unset", args: ["login", "--url", h], stdin: good,
     status: 0, modes: written},
    {name: "login xdg empty", args: ["login", "--url", h], stdin: good,
     env: {"XDG_CONFIG_HOME" => ""}, status: 0, modes: written},
    {name: "login xdg relative", args: ["login", "--url", h], stdin: good,
     env: {"XDG_CONFIG_HOME" => "rel/xdg"}, status: 0, modes: written},
    {name: "login xdg unwritable", args: ["login", "--url", h], stdin: good,
     env: {"XDG_CONFIG_HOME" => "%HOME%/blocker"},
     files: {"blocker" => "in the way"}, status: 1},
    {name: "login HOME unset", args: ["login", "--url", h], stdin: good,
     unset: ["HOME"], status: 1, stderr: no_home},
    {name: "login HOME empty", args: ["login", "--url", h], stdin: good,
     env: {"HOME" => ""}, status: 1, stderr: no_home},
    {name: "login HOME unset with xdg", args: ["login", "--url", h],
     stdin: good, unset: ["HOME"], status: 0, modes: xdg,
     env: {"XDG_CONFIG_HOME" => "%HOME%/xdg"}},
    {name: "whoami no config", args: ["whoami"], status: 1},
    {name: "whoami file", args: ["whoami"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "whoami json", args: ["--json", "whoami"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "whoami bad token", args: ["whoami"],
     config: saved.call(h, "bad"), status: 1},
    {name: "whoami env token", args: ["whoami"],
     env: {"HPRB_API_TOKEN" => "good-token"}, config: saved.call(h, "bad"),
     status: 0},
    {name: "whoami empty env token", args: ["whoami"],
     env: {"HPRB_API_TOKEN" => ""}, config: saved.call(h, "good-token"),
     status: 0},
    {name: "whoami env url", args: ["whoami", "--json"],
     env: {"HPRB_URL" => h}, config: saved.call(dead, "good-token"),
     status: 0},
    {name: "whoami env only", args: ["whoami"],
     env: {"HPRB_URL" => h, "HPRB_API_TOKEN" => "good-token"}, status: 0},
    {name: "whoami bad json", args: ["whoami"], config: "{nope", status: 1},
    {name: "whoami not an object", args: ["whoami"], config: "[1]",
     status: 1},
    {name: "whoami unreadable config", args: ["whoami"],
     config: saved.call(h, "good-token"), config_mode: 0o000, status: 1,
     stderr: cannot_read},
    {name: "whoami HOME unset", args: ["whoami"], unset: ["HOME"],
     status: 1, stderr: no_home},
    {name: "whoami HOME empty", args: ["whoami"], env: {"HOME" => ""},
     status: 1, stderr: no_home},
    {name: "whoami xdg absolute", args: ["whoami"],
     env: {"XDG_CONFIG_HOME" => "%HOME%/xdg"},
     files: {XDG_CONFIG => saved.call(h, "good-token")}, status: 0},
    {name: "whoami xdg relative", args: ["whoami"],
     env: {"XDG_CONFIG_HOME" => "xdg"}, config: saved.call(h, "good-token"),
     files: {XDG_CONFIG => saved.call(h, "bad")}, status: 0},
    {name: "whoami xdg empty", args: ["whoami"],
     env: {"XDG_CONFIG_HOME" => ""}, config: saved.call(h, "good-token"),
     files: {XDG_CONFIG => saved.call(h, "bad")}, status: 0},
    {name: "gallery list", args: ["gallery", "list"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "gallery list json", args: ["gallery", "list", "--json"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "gallery list json first", args: ["--json", "gallery", "list"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "gallery list empty", args: ["gallery", "list"],
     config: saved.call(h, "empty-list-token"), status: 0},
    {name: "gallery list empty json", args: ["gallery", "list", "--json"],
     config: saved.call(h, "empty-list-token"), status: 0},
    {name: "gallery list extra keys", args: ["gallery", "list", "--json"],
     config: saved.call(h, "extra-keys-token"), status: 0},
    {name: "gallery list env only", args: ["gallery", "list"],
     env: {"HPRB_URL" => h, "HPRB_API_TOKEN" => "good-token"}, status: 0},
    {name: "gallery list no config", args: ["gallery", "list"], status: 1},
    {name: "gallery list bad token", args: ["gallery", "list"],
     config: saved.call(h, "bad"), status: 1},
    {name: "gallery list bad shape", args: ["gallery", "list"],
     config: saved.call(h, "bad-shape-token"), status: 1},
    {name: "gallery list array reply", args: ["gallery", "list"],
     config: saved.call(h, "array-token"), status: 1},
    {name: "gallery list 500", args: ["gallery", "list"],
     config: saved.call(h, "boom-token"), status: 1},
    {name: "gallery list refused", args: ["gallery", "list"],
     config: saved.call(dead, "good-token"), status: 1},
    {name: "gallery no subcommand", args: ["gallery"], status: 2,
     stderr: "hprb: #{help_text("gallery")}"},
    {name: "gallery unknown subcommand", args: ["gallery", "frob"],
     status: 2, stderr: "hprb: unknown gallery command: frob\n"},
    {name: "gallery flag first", args: ["gallery", "--json", "list"],
     status: 2, stderr: "hprb: unknown gallery command: --json\n"},
    {name: "gallery list extra argument",
     args: ["gallery", "list", "extra"], status: 2,
     stderr: "hprb: unexpected argument: extra\n"},
    {name: "gallery list unknown flag", args: ["gallery", "list", "--nope"],
     status: 2, stderr: "hprb: invalid option: --nope\n"},
    {name: "gallery upload one", args: ["gallery", "upload", "--gallery",
      "7", "a.jpg"], files: {"a.jpg" => "abc"},
     config: saved.call(h, "good-token"), status: 0,
     stdout: "Uploaded a.jpg as image 42\n"},
    {name: "gallery upload several", args: ["gallery", "upload",
      "--gallery", "7", "a.jpg", "b.jpg", "c.jpg"],
     files: {"a.jpg" => "abc", "b.jpg" => "d" * 5000, "c.jpg" => "\x00\xff"},
     config: saved.call(h, "good-token"), status: 0,
     stdout: "Uploaded a.jpg as image 42\nUploaded b.jpg as image 43\n" \
             "Uploaded c.jpg as image 44\n"},
    {name: "gallery upload json", args: ["gallery", "upload", "--gallery",
      "7", "a.jpg", "b.jpg", "--json"],
     files: {"a.jpg" => "abc", "b.jpg" => "de"},
     config: saved.call(h, "good-token"), status: 0,
     stdout: "{\"images\":[{\"file\":\"a.jpg\",\"id\":42}," \
             "{\"file\":\"b.jpg\",\"id\":43}]}\n"},
    {name: "gallery upload json first", args: ["--json", "gallery",
      "upload", "--gallery", "7", "a.jpg"], files: {"a.jpg" => "abc"},
     config: saved.call(h, "good-token"), status: 0,
     stdout: "{\"images\":[{\"file\":\"a.jpg\",\"id\":42}]}\n"},
    {name: "gallery upload json later failure", args: ["gallery", "upload",
      "--gallery", "7", "--json", "a.jpg", "gone.jpg", "b.jpg"],
     files: {"a.jpg" => "abc", "b.jpg" => "de"},
     config: saved.call(h, "good-token"), status: 1,
     stdout: "{\"images\":[{\"file\":\"a.jpg\",\"id\":42}]}\n"},
    {name: "gallery upload json first failure", args: ["gallery", "upload",
      "--gallery", "7", "--json", "gone.jpg"],
     config: saved.call(h, "good-token"), status: 1,
     stdout: "{\"images\":[]}\n",
     stderr: "hprb: cannot read gone.jpg (Errno::ENOENT)\n"},
    {name: "gallery upload missing mid-run", args: ["gallery", "upload",
      "--gallery", "7", "a.jpg", "gone.jpg", "b.jpg"],
     files: {"a.jpg" => "abc", "b.jpg" => "de"},
     config: saved.call(h, "good-token"), status: 1,
     stdout: "Uploaded a.jpg as image 42\n"},
    {name: "gallery upload directory", args: ["gallery", "upload",
      "--gallery", "7", "."], config: saved.call(h, "good-token"),
     status: 1, stderr: "hprb: cannot read . (Errno::EISDIR)\n"},
    {name: "gallery upload empty file", args: ["gallery", "upload",
      "--gallery", "7", "e.jpg"], files: {"e.jpg" => ""},
     config: saved.call(h, "good-token"), status: 0,
     stdout: "Uploaded e.jpg as image 42\n"},
    {name: "gallery upload odd size", args: ["gallery", "upload",
      "--gallery", "7", "o.jpg"], files: {"o.jpg" => "o" * 1003},
     config: saved.call(h, "good-token"), status: 0,
     stdout: "Uploaded o.jpg as image 42\n"},
    {name: "gallery upload odd name", args: ["gallery", "upload",
      "--gallery", "7", "--json", "q\"b\\100%Ä ✓.jpg"],
     files: {"q\"b\\100%Ä ✓.jpg" => "abc"},
     config: saved.call(h, "good-token"), status: 0,
     stdout: "{\"images\":[{\"file\":\"q\\\"b\\\\100%Ä ✓.jpg\"," \
             "\"id\":42}]}\n"},
    {name: "gallery upload env only", args: ["gallery", "upload",
      "--gallery", "7", "a.jpg"], files: {"a.jpg" => "abc"},
     env: {"HPRB_URL" => h, "HPRB_API_TOKEN" => "good-token"}, status: 0,
     stdout: "Uploaded a.jpg as image 42\n"},
    {name: "gallery upload 400", args: ["gallery", "upload", "--gallery",
      "13", "a.jpg"], files: {"a.jpg" => "abc"},
     config: saved.call(h, "good-token"), status: 1,
     stderr: "\rUploading a.jpg: 0% (0.0 / 0.0 MB)" \
             "\rUploading a.jpg: 10% (0.0 / 0.0 MB)" \
             "\rUploading a.jpg: 20% (0.0 / 0.0 MB)" \
             "\rUploading a.jpg: 30% (0.0 / 0.0 MB)" \
             "\rUploading a.jpg: 40% (0.0 / 0.0 MB)" \
             "\rUploading a.jpg: 50% (0.0 / 0.0 MB)" \
             "\rUploading a.jpg: 60% (0.0 / 0.0 MB)" \
             "\rUploading a.jpg: 70% (0.0 / 0.0 MB)" \
             "\rUploading a.jpg: 80% (0.0 / 0.0 MB)" \
             "\rUploading a.jpg: 90% (0.0 / 0.0 MB)" \
             "\rUploading a.jpg: 100% (0.0 / 0.0 MB)\n" \
             "hprb: File is not an image\nhprb: File is too large\n"},
    {name: "gallery upload 404", args: ["gallery", "upload", "--gallery",
      "99", "a.jpg"], files: {"a.jpg" => "abc"},
     config: saved.call(h, "good-token"), status: 1},
    {name: "gallery upload dropped", args: ["gallery", "upload",
      "--gallery", "7", "a.jpg", "b.jpg"],
     files: {"a.jpg" => "abc", "b.jpg" => "de"},
     config: saved.call(h, "reset-token"), status: 1},
    {name: "gallery upload refused", args: ["gallery", "upload",
      "--gallery", "7", "a.jpg"], files: {"a.jpg" => "abc"},
     config: saved.call(dead, "good-token"), status: 1},
    {name: "gallery upload bad token", args: ["gallery", "upload",
      "--gallery", "7", "a.jpg"], files: {"a.jpg" => "abc"},
     config: saved.call(h, "bad"), status: 1},
    {name: "gallery upload https", args: ["gallery", "upload", "--gallery",
      "7", "a.jpg"], files: {"a.jpg" => "abc"}, trust: true,
     config: saved.call(s, "good-token"), status: 0,
     stdout: "Uploaded a.jpg as image 42\n"},
    {name: "gallery upload https untrusted", args: ["gallery", "upload",
      "--gallery", "7", "a.jpg"], files: {"a.jpg" => "abc"},
     config: saved.call(s, "good-token"), status: 1},
    {name: "gallery upload https dropped", args: ["gallery", "upload",
      "--gallery", "7", "a.jpg"], files: {"a.jpg" => "abc"}, trust: true,
     config: saved.call(s, "reset-token"), status: 1},
    {name: "gallery upload https dropped early", args: ["gallery",
      "upload", "--gallery", "7", "a.jpg"], files: {"a.jpg" => "abc"},
     trust: true, config: saved.call(s, "early-reset-token"), status: 1,
     stdout: "", stderr: "#{uploaded_a_jpg}hprb: cannot reach #{s}: " \
       "connection lost; the server may have saved a.jpg. Check " \
       "gallery 7 before you upload it again.\n"},
    {name: "gallery upload no config", args: ["gallery", "upload",
      "--gallery", "7", "--json", "a.jpg"], files: {"a.jpg" => "abc"},
     status: 1, stdout: "",
     stderr: "hprb: not logged in; run hprb login\n"},
    {name: "gallery upload no gallery", args: ["gallery", "upload", "a.jpg"],
     config: saved.call(h, "good-token"), status: 2, stdout: "",
     stderr: "hprb: #{usage_text("gallery upload")}"},
    {name: "gallery upload empty gallery", args: ["gallery", "upload",
      "--gallery", "", "a.jpg"], config: saved.call(h, "good-token"),
     status: 2, stdout: "",
     stderr: "hprb: #{usage_text("gallery upload")}"},
    {name: "gallery upload no files", args: ["gallery", "upload",
      "--json", "--gallery", "7"], config: saved.call(h, "good-token"),
     status: 2, stdout: "",
     stderr: "hprb: #{usage_text("gallery upload")}"},
    {name: "gallery upload gallery without value", args: ["gallery",
      "upload", "--gallery"], status: 2, stdout: "",
     stderr: "hprb: missing argument: --gallery\n"},
    {name: "gallery upload unknown flag", args: ["gallery", "upload",
      "--nope"], status: 2, stdout: "",
     stderr: "hprb: invalid option: --nope\n"},
    {name: "issue view", args: ["issue", "view", "INFRA-1"],
     config: saved.call(h, "good-token"), status: 0,
     stdout: "INFRA-1  Fix Äpfel ✓\n#{UPDATED_URL_LINE}" \
             "Status: in_progress\n" \
             "PR: https://github.com/o/r/pull/1\n" \
             "Parent: INFRA-9\nLabels: A, B, C\n\n" \
             "Sub-issues (2 of 3 closed):\n" \
             "  INFRA-14   done         Say \"hi\" \\ now\nthen go\n" \
             "  INFRA-15   in_progress  Äpfel ✓\n" \
             "  INFRA-100  cancelled    Dropped\n" \
             "Blocks:\n  INFRA-13  backlog      Deploy Äpfel ✓\n" \
             "  HP-100    ready        Second blocks\n" \
             "Blocked by:\n  INFRA-9   done         Audit\n" \
             "Related:\n  OPS-4     in_progress  Vault\n" \
             "Duplicate of:\n  INFRA-20  backlog      Same bug\n" \
             "Duplicated by:\n  INFRA-21  ready        Copy\n" \
             "parent:\n  X-1       backlog      Unknown type\n" \
             "\nOne\nTwo\n\n- Three\n"},
    {name: "issue view json", args: ["issue", "view", "INFRA-1", "--json"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue view json first",
     args: ["--json", "issue", "view", "INFRA-1"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue view json before id",
     args: ["issue", "view", "--json", "INFRA-1"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue view bare", args: ["issue", "view", "INFRA-2"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue view bare json",
     args: ["issue", "view", "INFRA-2", "--json"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue view spaced key", args: ["issue", "view", "In-fra x-3"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue view slashed key", args: ["issue", "view", "a/b-1"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue view extra keys",
     args: ["issue", "view", "INFRA-1", "--json"],
     config: saved.call(h, "extra-keys-token"), status: 0},
    {name: "issue view not found", args: ["issue", "view", "NOPE-9"],
     config: saved.call(h, "good-token"), status: 1,
     stderr: "hprb: Issue not found (HTTP 404)\n"},
    {name: "issue view no config", args: ["issue", "view", "INFRA-1"],
     status: 1, stderr: "hprb: not logged in; run hprb login\n"},
    {name: "issue view bad token", args: ["issue", "view", "INFRA-1"],
     config: saved.call(h, "bad"), status: 1},
    {name: "issue view bad shape", args: ["issue", "view", "INFRA-1"],
     config: saved.call(h, "bad-shape-token"), status: 1},
    {name: "issue view array reply", args: ["issue", "view", "INFRA-1"],
     config: saved.call(h, "array-token"), status: 1},
    {name: "issue view 500", args: ["issue", "view", "INFRA-1"],
     config: saved.call(h, "boom-token"), status: 1},
    {name: "issue view links", args: ["issue", "view", "INFRA-1"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue view links json",
     args: ["issue", "view", "INFRA-1", "--json"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue view links no description",
     args: ["issue", "view", "INFRA-3"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue view links no pr", args: ["issue", "view", "INFRA-4"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue view links no pr json",
     args: ["issue", "view", "INFRA-4", "--json"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue view bad links 1",
     args: ["issue", "view", "BAD-1"],
     config: saved.call(h, "good-token"), status: 1,
     stderr: "hprb: unexpected response from #{h}\n"},
    {name: "issue view bad links 2",
     args: ["issue", "view", "BAD-2"],
     config: saved.call(h, "good-token"), status: 1,
     stderr: "hprb: unexpected response from #{h}\n"},
    {name: "issue view bad links 3",
     args: ["issue", "view", "BAD-3"],
     config: saved.call(h, "good-token"), status: 1,
     stderr: "hprb: unexpected response from #{h}\n"},
    {name: "issue view bad links 4",
     args: ["issue", "view", "BAD-4"],
     config: saved.call(h, "good-token"), status: 1,
     stderr: "hprb: unexpected response from #{h}\n"},
    {name: "issue view bad links 5",
     args: ["issue", "view", "BAD-5"],
     config: saved.call(h, "good-token"), status: 1,
     stderr: "hprb: unexpected response from #{h}\n"},
    {name: "issue view bad links 6",
     args: ["issue", "view", "BAD-6"],
     config: saved.call(h, "good-token"), status: 1,
     stderr: "hprb: unexpected response from #{h}\n"},
    {name: "issue view sub-issues no links",
     args: ["issue", "view", "INFRA-5"],
     config: saved.call(h, "good-token"), status: 0,
     stdout: "INFRA-5  Bare\nURL: http://localhost:3000/issues/INFRA-5\n" \
             "Status: backlog\n\n" \
             "Sub-issues (1 of 1 closed):\n" \
             "  INFRA-14  done  Say \"hi\" \\ now\nthen go\n"},
    {name: "issue view sub-issues no links json",
     args: ["issue", "view", "INFRA-5", "--json"],
     config: saved.call(h, "good-token"), status: 0},
    *(1..10).map do |number|
      {name: "issue view bad sub-issues #{number}",
       args: ["issue", "view", "SUB-#{number}"],
       config: saved.call(h, "good-token"), status: 1,
       stderr: "hprb: unexpected response from #{h}\n"}
    end,
    {name: "issue view no identifier", args: ["issue", "view"], status: 2,
     config: saved.call(h, "good-token"),
     stderr: "hprb: #{usage_text("issue view")}"},
    {name: "issue view empty identifier", args: ["issue", "view", ""],
     status: 2, config: saved.call(h, "good-token"),
     stderr: "hprb: #{usage_text("issue view")}"},
    {name: "issue view extra argument",
     args: ["issue", "view", "INFRA-1", "INFRA-2"], status: 2,
     config: saved.call(h, "good-token"),
     stderr: "hprb: unexpected argument: INFRA-2\n"},
    {name: "issue list", args: ["issue", "list"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue list json", args: ["issue", "list", "--json"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue list json first", args: ["--json", "issue", "list"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue list empty", args: ["issue", "list"],
     config: saved.call(h, "empty-list-token"), status: 0},
    {name: "issue list extra keys", args: ["issue", "list", "--json"],
     config: saved.call(h, "extra-keys-token"), status: 0},
    {name: "issue list project", args: ["issue", "list", "--project", "INFRA"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue list status", args: ["issue", "list", "--status", "done"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue list all", args: ["issue", "list", "--all"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue list project all",
     args: ["issue", "list", "--all", "--project", "a/b&c=d"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue list encoded filters",
     args: ["issue", "list", "--status", "ready,in_review",
       "--project", "In-fra x"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue list unicode project",
     args: ["issue", "list", "--project", "Ümlaut"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue list search unicode",
     args: ["issue", "list", "--search", "café & 50%"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue list search empty",
     args: ["issue", "list", "--search", ""],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue list search with flags",
     args: ["issue", "list", "--search", "x", "--all", "--project", "INFRA"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue list search missing value",
     args: ["issue", "list", "--search"],
     config: saved.call(h, "good-token"), status: 2,
     stderr: "hprb: missing argument: --search\n"},
    {name: "issue list label",
     args: ["issue", "list", "--label", "X"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue list labels encoded",
     args: ["issue", "list", "--label", "a, b", "--label", "  bUg ",
       "--project", "INFRA", "--all"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue list label unknown",
     args: ["issue", "list", "--label", "nope"],
     config: saved.call(h, "good-token"), status: 1},
    {name: "issue list label missing value",
     args: ["issue", "list", "--label"],
     config: saved.call(h, "good-token"), status: 2,
     stderr: "hprb: missing argument: --label\n"},
    {name: "issue list unknown project",
     args: ["issue", "list", "--project", "NOPE"],
     config: saved.call(h, "good-token"), status: 1},
    {name: "issue list unknown status",
     args: ["issue", "list", "--status", "bogus"],
     config: saved.call(h, "good-token"), status: 1},
    {name: "issue list all and status",
     args: ["issue", "list", "--all", "--status", "done"], status: 2,
     config: saved.call(h, "good-token"),
     stderr: "hprb: --all and --status cannot be used together\n"},
    {name: "issue list no config", args: ["issue", "list"], status: 1},
    {name: "issue list bad shape", args: ["issue", "list"],
     config: saved.call(h, "bad-shape-token"), status: 1},
    {name: "issue list missing pr_url", args: ["issue", "list"],
     config: saved.call(h, "no-pr-url-token"), status: 1},
    {name: "issue list bad token", args: ["issue", "list"],
     config: saved.call(h, "bad"), status: 1,
     stderr: "hprb: Token is missing or invalid (HTTP 401)\n"},
    {name: "issue list bad token json filters",
     args: ["issue", "list", "--json", "--status", "done"],
     config: saved.call(h, "bad"), status: 1,
     stderr: "hprb: Token is missing or invalid (HTTP 401)\n"},
    {name: "issue list extra argument", args: ["issue", "list", "extra"],
     status: 2, stderr: "hprb: unexpected argument: extra\n"},
    {name: "issue list missing status", args: ["issue", "list", "--status"],
     status: 2, stderr: "hprb: missing argument: --status\n"},
    {name: "issue list missing project",
     args: ["issue", "list", "--project"], status: 2,
     stderr: "hprb: missing argument: --project\n"},
    {name: "issue list unknown flag", args: ["issue", "list", "--nope"],
     status: 2, stderr: "hprb: invalid option: --nope\n"},
    {name: "issue no subcommand", args: ["issue"], status: 2,
     stderr: "hprb: #{help_text("issue")}"},
    {name: "issue unknown subcommand", args: ["issue", "frob"], status: 2,
     stderr: "hprb: unknown issue command: frob\n#{help_text("issue")}"},
    {name: "issue update all", args: ["issue", "update", "INFRA-1",
      "--description", "a\r\nÄ", "--pr-url", "https://e.com/1", "--status",
      "in_progress", "--title", "tïtle ✓", "--json"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue update identifier only title", args: ["issue", "update",
      "INFRA-2", "--title", "T"],
     config: saved.call(h, "good-token"), status: 0,
     stdout: "INFRA-2\n#{BARE_URL_LINE}"},
    {name: "issue update shows parent and labels", args: ["issue", "update",
      "INFRA-1", "--title", "T"],
     config: saved.call(h, "good-token"), status: 0,
     stdout: "INFRA-1\n#{UPDATED_URL_LINE}Parent: INFRA-9\n" \
             "Labels: A, B, C\n"},
    {name: "issue update json first", args: ["--json", "issue", "update",
      "INFRA-1", "--status", "done"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue update clear", args: ["issue", "update", "INFRA-1",
      "--pr-url", "", "--description", "", "--json"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue update description file", args: ["issue", "update",
      "INFRA-1", "--description-file", "d.md", "--json"],
     files: {"d.md" => "# Head\r\n\nÄpfel ✓ \"q\" \\\n- x\n"},
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue update description stdin", args: ["issue", "update",
      "a/b-1", "--description-file", "-", "--json"],
     stdin: "Äpfel\n", config: saved.call(h, "good-token"), status: 0},
    {name: "issue update encoded identifier", args: ["issue", "update",
      "In-fra x-3", "--title", "T"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue update missing file", args: ["issue", "update", "INFRA-1",
      "--description-file", "no.md"],
     config: saved.call(h, "good-token"), status: 1,
     stderr: "hprb: cannot read no.md (Errno::ENOENT)\n"},
    {name: "issue update blank title", args: ["issue", "update", "INFRA-1",
      "--title", ""], config: saved.call(h, "good-token"), status: 1,
     stderr: "hprb: Title can't be blank\n"},
    {name: "issue update bad status", args: ["issue", "update", "INFRA-1",
      "--status", "bogus"], config: saved.call(h, "good-token"), status: 1,
     stderr: "hprb: Status is not included in the list\n"},
    {name: "issue update not found", args: ["issue", "update", "NOPE-1",
      "--title", "T"], config: saved.call(h, "good-token"), status: 1,
     stderr: "hprb: Issue not found (HTTP 404)\n"},
    {name: "issue update bad token", args: ["issue", "update", "INFRA-1",
      "--title", "T"], config: saved.call(h, "bad"), status: 1,
     stderr: "hprb: Token is missing or invalid (HTTP 401)\n"},
    {name: "issue update no config", args: ["issue", "update", "INFRA-1",
      "--title", "T"], status: 1},
    {name: "issue update bad shape", args: ["issue", "update", "INFRA-1",
      "--title", "T"], config: saved.call(h, "bad-shape-token"), status: 1},
    {name: "issue update nothing", args: ["issue", "update", "INFRA-1"],
     config: saved.call(h, "good-token"), status: 2,
     stderr: "hprb: nothing to update\n#{UPDATE_USAGE}"},
    {name: "issue update json only", args: ["issue", "update", "INFRA-1",
      "--json"], config: saved.call(h, "good-token"), status: 2,
     stderr: "hprb: nothing to update\n#{UPDATE_USAGE}"},
    {name: "issue update no identifier", args: ["issue", "update"],
     status: 2,
     stderr: "hprb: #{UPDATE_USAGE}"},
    {name: "issue update extra argument", args: ["issue", "update",
      "INFRA-1", "--title", "T", "OTHER-2"],
     config: saved.call(h, "good-token"), status: 2,
     stderr: "hprb: unexpected argument: OTHER-2\n"},
    {name: "issue update both descriptions", args: ["issue", "update",
      "INFRA-1", "--description", "a", "--description-file", "-"],
     status: 2,
     stderr: "hprb: --description and --description-file cannot be " \
             "used together\n"},
    {name: "issue create", args: ["issue", "create", "--project", "INFRA",
      "--title", "Fix Äpfel ✓"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue create second project", args: ["issue", "create",
      "--project", "HP", "--title", "T"],
     config: saved.call(h, "good-token"), status: 0,
     stdout: "HP-42\n#{CREATED_URL_LINE}"},
    {name: "issue create json", args: ["--json", "issue", "create",
      "--project", "INFRA", "--title", "T", "--status", "in_progress"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue create inline description", args: ["issue", "create",
      "--project", "INFRA", "--title", "T", "--json",
      "--description", "a \"q\" \\ Ü\r\nb"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue create description file", args: ["issue", "create",
      "--project", "INFRA", "--title", "T", "--json",
      "--description-file", "d.md"],
     files: {"d.md" => "# Head\r\n\nÄpfel ✓ \"q\" \\\n- x\n"},
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue create description stdin", args: ["issue", "create",
      "--project", "INFRA", "--title", "T", "--json",
      "--description-file", "-"],
     stdin: "line one\nÄpfel ✓\n\n```\ncode\n```\n",
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue create empty stdin", args: ["issue", "create",
      "--project", "INFRA", "--title", "T", "--json",
      "--description-file", "-"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue create empty file", args: ["issue", "create",
      "--project", "INFRA", "--title", "T", "--json",
      "--description-file", "e.md"], files: {"e.md" => ""},
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue create missing file", args: ["issue", "create",
      "--project", "INFRA", "--title", "T", "--description-file", "no.md"],
     config: saved.call(h, "good-token"), status: 1,
     stderr: "hprb: cannot read no.md (Errno::ENOENT)\n"},
    {name: "issue create both descriptions", args: ["issue", "create",
      "--project", "INFRA", "--title", "T", "--description", "x",
      "--description-file", "-"],
     config: saved.call(h, "good-token"), status: 2,
     stderr: "hprb: --description and --description-file cannot be " \
             "used together\n"},
    {name: "issue create no title", args: ["issue", "create",
      "--project", "INFRA"], config: saved.call(h, "good-token"), status: 2,
     stderr: "hprb: #{CREATE_USAGE}"},
    {name: "issue create no project", args: ["issue", "create",
      "--title", "T"], config: saved.call(h, "good-token"), status: 2,
     stderr: "hprb: #{CREATE_USAGE}"},
    {name: "issue create validation", args: ["issue", "create",
      "--project", "INFRA", "--title", " ", "--status", "bogus"],
     config: saved.call(h, "good-token"), status: 1,
     stderr: "hprb: Title can't be blank\n" \
             "hprb: Status is not included in the list\n"},
    {name: "issue create unknown project", args: ["issue", "create",
      "--project", "NOPE", "--title", "T"],
     config: saved.call(h, "good-token"), status: 1,
     stderr: "hprb: Project not found (HTTP 404)\n"},
    {name: "issue create bad token", args: ["issue", "create",
      "--project", "INFRA", "--title", "T"],
     config: saved.call(h, "bad"), status: 1,
     stderr: "hprb: Token is missing or invalid (HTTP 401)\n"},
    {name: "issue create https", args: ["issue", "create",
      "--project", "INFRA", "--title", "T", "--description-file", "-"],
     stdin: "Äpfel ✓\n", trust: true,
     config: saved.call(s, "good-token"), status: 0},
    {name: "issue create json after", args: ["issue", "create", "--project",
      "INFRA", "--title", "T", "--json"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "issue create empty title", args: ["issue", "create",
      "--project", "INFRA", "--title", ""],
     config: saved.call(h, "good-token"), status: 2,
     stderr: "hprb: #{CREATE_USAGE}"},
    {name: "issue create flag without value", args: ["issue", "create",
      "--project", "INFRA", "--title"],
     config: saved.call(h, "good-token"), status: 2,
     stderr: "hprb: missing argument: --title\n"},
    {name: "issue create unknown flag", args: ["issue", "create", "--nope"],
     config: saved.call(h, "good-token"), status: 2,
     stderr: "hprb: invalid option: --nope\n"},
    {name: "issue create extra word", args: ["issue", "create",
      "--project", "INFRA", "--title", "T", "extra"],
     config: saved.call(h, "good-token"), status: 2,
     stderr: "hprb: unexpected argument: extra\n"},
    {name: "issue create bad shape", args: ["issue", "create",
      "--project", "INFRA", "--title", "T"],
     config: saved.call(h, "bad-shape-token"), status: 1},
    {name: "issue create no config", args: ["issue", "create",
      "--project", "INFRA", "--title", "T"], status: 1},
    {name: "issue create bad utf8 file", args: ["issue", "create",
      "--project", "INFRA", "--title", "T", "--description-file", "b.md"],
     files: {"b.md" => "\xff\xfe bad"},
     config: saved.call(h, "good-token"), status: 1},
    {name: "issue view bad parent", args: ["issue", "view", "BAD-7"],
     config: g, status: 1},
    {name: "issue view labels not array", args: ["issue", "view", "BAD-8"],
     config: g, status: 1},
    {name: "issue view label not string", args: ["issue", "view", "BAD-9"],
     config: g, status: 1},
    {name: "issue create labels", args: ["issue", "create", "--project",
      "INFRA", "--title", "T", "--label", "A", "--label", "B, C"],
     config: g, status: 0,
     stdout: "INFRA-42\n#{CREATED_URL_LINE}Labels: A, B, C\n"},
    {name: "issue create parent json", args: ["issue", "create", "--project",
      "INFRA", "--title", "T", "--parent", "INFRA-9", "--json"],
     config: g, status: 0},
    {name: "issue create parent and labels", args: ["issue", "create",
      "--project", "INFRA", "--title", "T", "--label", "A", "--parent",
      "INFRA-9"],
     config: g, status: 0,
     stdout: "INFRA-42\n#{CREATED_URL_LINE}Parent: INFRA-9\nLabels: A\n"},
    {name: "issue create unknown label", args: ["issue", "create",
      "--project", "INFRA", "--title", "T", "--label", "UNKNOWN"],
     config: g, status: 1, stderr: "hprb: Unknown Label: UNKNOWN\n"},
    {name: "issue create unknown parent", args: ["issue", "create",
      "--project", "INFRA", "--title", "T", "--parent", "NOPE-1"],
     config: g, status: 1, stderr: "hprb: Parent not found\n"},
    {name: "issue update add label", args: ["issue", "update", "INFRA-1",
      "--add-label", "D", "--json"], config: g, status: 0},
    {name: "issue update add label human", args: ["issue", "update",
      "INFRA-1", "--add-label", "D"], config: g, status: 0,
     stdout: "INFRA-1\n#{UPDATED_URL_LINE}Parent: INFRA-9\n" \
             "Labels: A, B, C, D\n"},
    {name: "issue update add label other case", args: ["issue", "update",
      "INFRA-1", "--add-label", "a", "--json"], config: g, status: 0},
    {name: "issue update remove label", args: ["issue", "update", "INFRA-1",
      "--remove-label", "A", "--json"], config: g, status: 0},
    {name: "issue update remove label other case", args: ["issue", "update",
      "INFRA-1", "--remove-label", "a", "--json"], config: g, status: 0},
    {name: "issue update remove absent label", args: ["issue", "update",
      "INFRA-1", "--remove-label", "Z", "--json"], config: g, status: 0},
    {name: "issue update remove every label", args: ["issue", "update",
      "INFRA-1", "--remove-label", "A", "--remove-label", "B, C"],
     config: g, status: 0,
     stdout: "INFRA-1\n#{UPDATED_URL_LINE}Parent: INFRA-9\n"},
    {name: "issue update add and remove", args: ["issue", "update",
      "INFRA-1", "--title", "T", "--add-label", "D", "--remove-label", "A",
      "--json"], config: g, status: 0},
    {name: "issue update label conflict", args: ["issue", "update",
      "INFRA-1", "--add-label", "X", "--remove-label", "x"],
     config: g, status: 2,
     stderr: "hprb: --add-label and --remove-label both name X\n"},
    {name: "issue update unknown label", args: ["issue", "update",
      "INFRA-1", "--add-label", "UNKNOWN"], config: g, status: 1,
     stderr: "hprb: Unknown Label: UNKNOWN\n"},
    {name: "issue update add non-ascii label", args: ["issue", "update",
      "INFRA-1", "--add-label", "Äpfel ✓", "--json"], config: g, status: 0},
    {name: "issue update label bad shape", args: ["issue", "update",
      "INFRA-1", "--add-label", "D"],
     config: saved.call(h, "bad-shape-token"), status: 1},
    {name: "issue update parent", args: ["issue", "update", "INFRA-2",
      "--parent", "INFRA-9", "--json"], config: g, status: 0},
    {name: "issue update clear parent", args: ["issue", "update", "INFRA-1",
      "--parent", ""], config: g, status: 0,
     stdout: "INFRA-1\n#{UPDATED_URL_LINE}Labels: A, B, C\n"},
    {name: "issue update unknown parent", args: ["issue", "update",
      "INFRA-1", "--parent", "NOPE-1"], config: g, status: 1,
     stderr: "hprb: Parent not found\n"},
    {name: "issue update bad parent reply", args: ["issue", "update",
      "BAD-7", "--title", "T"], config: g, status: 1},
    {name: "issue update bad labels reply", args: ["issue", "update",
      "BAD-8", "--title", "T"], config: g, status: 1},
    {name: "issue comment add file", args: ["issue", "comment", "add",
      "INFRA-1", "--body-file", "c.md"],
     files: {"c.md" => "# Head\r\n\nÄpfel ✓ \"q\" \\\n"},
     config: g, status: 0, stdout: ""},
    {name: "issue comment add stdin", args: ["issue", "comment", "add",
      "INFRA-1", "--body-file", "-"], stdin: "Äpfel\nline\n",
     config: g, status: 0, stdout: ""},
    {name: "issue comment add json", args: ["issue", "comment", "add",
      "INFRA-1", "--body-file", "-", "--json"], stdin: "Äpfel",
     config: g, status: 0},
    {name: "issue comment add json first", args: ["--json", "issue",
      "comment", "add", "INFRA-1", "--body-file", "-"], stdin: "x",
     config: g, status: 0},
    {name: "issue comment add encoded identifier", args: ["issue",
      "comment", "add", "a/b-1", "--body-file", "-"], stdin: "x",
     config: g, status: 1, stderr: "hprb: Issue not found (HTTP 404)\n"},
    {name: "issue comment add empty body", args: ["issue", "comment", "add",
      "INFRA-1", "--body-file", "-"], stdin: " \n",
     config: g, status: 1, stderr: "hprb: Body can't be blank\n"},
    {name: "issue comment add unknown issue", args: ["issue", "comment",
      "add", "NOPE-9", "--body-file", "-"], stdin: "x",
     config: g, status: 1, stderr: "hprb: Issue not found (HTTP 404)\n"},
    {name: "issue comment add no file", args: ["issue", "comment", "add",
      "INFRA-1"], config: g, status: 2,
     stderr: "hprb: #{COMMENT_ADD_USAGE}"},
    {name: "issue comment add no identifier", args: ["issue", "comment",
      "add", "--body-file", "-"], config: g, status: 2,
     stderr: "hprb: #{COMMENT_ADD_USAGE}"},
    {name: "issue comment add extra argument", args: ["issue", "comment",
      "add", "INFRA-1", "INFRA-2", "--body-file", "-"], config: g,
     status: 2, stderr: "hprb: unexpected argument: INFRA-2\n"},
    {name: "issue comment add missing file", args: ["issue", "comment",
      "add", "INFRA-1", "--body-file", "no.md"], config: g, status: 1,
     stderr: "hprb: cannot read no.md (Errno::ENOENT)\n"},
    {name: "issue comment add bad utf8", args: ["issue", "comment", "add",
      "INFRA-1", "--body-file", "b.md"], files: {"b.md" => "\xff\xfe bad"},
     config: g, status: 1, stderr: "hprb: body is not valid UTF-8\n"},
    {name: "issue comment add no config", args: ["issue", "comment", "add",
      "INFRA-1", "--body-file", "-"], stdin: "x", status: 1},
    {name: "issue comment add bad shape", args: ["issue", "comment", "add",
      "INFRA-1", "--body-file", "-"], stdin: "x",
     config: saved.call(h, "bad-shape-token"), status: 1},
    {name: "issue comment delete", args: ["issue", "comment", "delete",
      "INFRA-1", "2"], config: g, status: 0, stdout: ""},
    {name: "issue comment delete json", args: ["issue", "comment", "delete",
      "INFRA-1", "2", "--json"], config: g, status: 0},
    {name: "issue comment delete json first", args: ["--json", "issue",
      "comment", "delete", "INFRA-1", "1"], config: g, status: 0},
    {name: "issue comment delete encoded id", args: ["issue", "comment",
      "delete", "INFRA-1", "1/2"], config: g, status: 1,
     stderr: "hprb: Comment not found (HTTP 404)\n"},
    {name: "issue comment delete unknown comment", args: ["issue", "comment",
      "delete", "INFRA-1", "9"], config: g, status: 1,
     stderr: "hprb: Comment not found (HTTP 404)\n"},
    {name: "issue comment delete unknown issue", args: ["issue", "comment",
      "delete", "NOPE-9", "1"], config: g, status: 1,
     stderr: "hprb: Issue not found (HTTP 404)\n"},
    {name: "issue comment delete no comment id", args: ["issue", "comment",
      "delete", "INFRA-1"], config: g, status: 2,
     stderr: "hprb: #{COMMENT_DELETE_USAGE}"},
    {name: "issue comment delete no arguments", args: ["issue", "comment",
      "delete"], config: g, status: 2,
     stderr: "hprb: #{COMMENT_DELETE_USAGE}"},
    {name: "issue comment delete extra argument", args: ["issue", "comment",
      "delete", "INFRA-1", "1", "2"], config: g, status: 2,
     stderr: "hprb: unexpected argument: 2\n"},
    {name: "issue comment delete no config", args: ["issue", "comment",
      "delete", "INFRA-1", "1"], status: 1},
    {name: "issue comment delete bad shape", args: ["issue", "comment",
      "delete", "INFRA-1", "1"], config: saved.call(h, "bad-shape-token"),
     status: 1},
    {name: "issue delete", args: ["issue", "delete", "INFRA-1"], config: g,
     status: 0, stdout: ""},
    {name: "issue delete json", args: ["issue", "delete", "INFRA-1",
      "--json"], config: g, status: 0},
    {name: "issue delete json first", args: ["--json", "issue", "delete",
      "INFRA-2"], config: g, status: 0},
    {name: "issue delete encoded", args: ["issue", "delete", "a/b-1"],
     config: g, status: 0, stdout: ""},
    {name: "issue delete unknown", args: ["issue", "delete", "NOPE-9"],
     config: g, status: 1, stderr: "hprb: Issue not found (HTTP 404)\n"},
    {name: "issue delete no arguments", args: ["issue", "delete"],
     config: g, status: 2, stderr: "hprb: #{ISSUE_DELETE_USAGE}"},
    {name: "issue delete extra argument", args: ["issue", "delete",
      "INFRA-1", "extra"], config: g, status: 2,
     stderr: "hprb: unexpected argument: extra\n"},
    {name: "issue delete no config", args: ["issue", "delete", "INFRA-1"],
     status: 1},
    {name: "issue delete bad shape", args: ["issue", "delete", "INFRA-1"],
     config: saved.call(h, "bad-shape-token"), status: 1},
    {name: "issue comment edit file", args: ["issue", "comment", "edit",
      "INFRA-1", "2", "--body-file", "c.md"],
     files: {"c.md" => "# Head\r\n\nÄpfel ✓ \"q\" \\\n"},
     config: g, status: 0, stdout: ""},
    {name: "issue comment edit stdin", args: ["issue", "comment", "edit",
      "INFRA-1", "1", "--body-file", "-"], stdin: "Äpfel\nline\n",
     config: g, status: 0, stdout: ""},
    {name: "issue comment edit json", args: ["issue", "comment", "edit",
      "INFRA-1", "2", "--body-file", "-", "--json"], stdin: "Äpfel",
     config: g, status: 0},
    {name: "issue comment edit json first", args: ["--json", "issue",
      "comment", "edit", "INFRA-1", "1", "--body-file", "-"], stdin: "x",
     config: g, status: 0},
    {name: "issue comment edit encoded id", args: ["issue", "comment",
      "edit", "INFRA-1", "1/2", "--body-file", "-"], stdin: "x",
     config: g, status: 1, stderr: "hprb: Comment not found (HTTP 404)\n"},
    {name: "issue comment edit unknown comment", args: ["issue", "comment",
      "edit", "INFRA-1", "9", "--body-file", "-"], stdin: "x",
     config: g, status: 1, stderr: "hprb: Comment not found (HTTP 404)\n"},
    {name: "issue comment edit unknown issue", args: ["issue", "comment",
      "edit", "NOPE-9", "1", "--body-file", "-"], stdin: "x",
     config: g, status: 1, stderr: "hprb: Issue not found (HTTP 404)\n"},
    {name: "issue comment edit empty body", args: ["issue", "comment",
      "edit", "INFRA-1", "1", "--body-file", "-"], stdin: " \n",
     config: g, status: 1, stderr: "hprb: Body can't be blank\n"},
    {name: "issue comment edit no file", args: ["issue", "comment", "edit",
      "INFRA-1", "1"], config: g, status: 2,
     stderr: "hprb: #{COMMENT_EDIT_USAGE}"},
    {name: "issue comment edit no comment id", args: ["issue", "comment",
      "edit", "INFRA-1", "--body-file", "-"], config: g, status: 2,
     stderr: "hprb: #{COMMENT_EDIT_USAGE}"},
    {name: "issue comment edit no identifier", args: ["issue", "comment",
      "edit", "--body-file", "-"], config: g, status: 2,
     stderr: "hprb: #{COMMENT_EDIT_USAGE}"},
    {name: "issue comment edit extra argument", args: ["issue", "comment",
      "edit", "INFRA-1", "1", "2", "--body-file", "-"], config: g,
     status: 2, stderr: "hprb: unexpected argument: 2\n"},
    {name: "issue comment edit missing file", args: ["issue", "comment",
      "edit", "INFRA-1", "1", "--body-file", "no.md"], config: g, status: 1,
     stderr: "hprb: cannot read no.md (Errno::ENOENT)\n"},
    {name: "issue comment edit bad utf8", args: ["issue", "comment", "edit",
      "INFRA-1", "1", "--body-file", "b.md"], files: {"b.md" => "\xff bad"},
     config: g, status: 1, stderr: "hprb: body is not valid UTF-8\n"},
    {name: "issue comment edit no config", args: ["issue", "comment", "edit",
      "INFRA-1", "1", "--body-file", "-"], stdin: "x", status: 1},
    {name: "issue comment edit bad shape", args: ["issue", "comment", "edit",
      "INFRA-1", "1", "--body-file", "-"], stdin: "x",
     config: saved.call(h, "bad-shape-token"), status: 1},
    {name: "issue comment list", args: ["issue", "comment", "list",
      "INFRA-1"], config: g, status: 0,
     stdout: "#1 2026-12-01T10:00:00.000Z (edited)\nFirst\nline two\n\n" \
             "#2 2026-12-02T10:00:00.000Z via agent\nÄpfel ✓\n"},
    {name: "issue comment list json", args: ["issue", "comment", "list",
      "INFRA-1", "--json"], config: g, status: 0},
    {name: "issue comment list empty", args: ["issue", "comment", "list",
      "INFRA-2"], config: g, status: 0, stdout: "No comments.\n"},
    {name: "issue comment list empty json", args: ["--json", "issue",
      "comment", "list", "INFRA-2"], config: g, status: 0,
     stdout: "{\"comments\":[]}\n"},
    {name: "issue comment list unknown issue", args: ["issue", "comment",
      "list", "NOPE-9"], config: g, status: 1,
     stderr: "hprb: Issue not found (HTTP 404)\n"},
    {name: "issue comment list no identifier", args: ["issue", "comment",
      "list"], config: g, status: 2,
     stderr: "hprb: #{usage_text("issue comment list")}"},
    {name: "issue comment list extra argument", args: ["issue", "comment",
      "list", "INFRA-1", "INFRA-2"], config: g, status: 2,
     stderr: "hprb: unexpected argument: INFRA-2\n"},
    {name: "issue comment list no config", args: ["issue", "comment",
      "list", "INFRA-1"], status: 1},
    {name: "issue comment list bad shape", args: ["issue", "comment",
      "list", "INFRA-1"], config: saved.call(h, "bad-shape-token"),
     status: 1},
    {name: "issue comment no subcommand", args: ["issue", "comment"],
     status: 2,
     stderr: "hprb: #{help_text("issue comment")}"},
    {name: "issue comment unknown subcommand", args: ["issue", "comment",
      "frob"], status: 2,
     stderr: "hprb: unknown issue comment command: frob\n" \
             "#{help_text("issue comment")}"},
    {name: "issue link add blocks", args: ["issue", "link", "add", "INFRA-1",
      "blocks", "INFRA-2"], config: g, status: 0,
     stdout: "INFRA-1 blocks INFRA-2\n"},
    {name: "issue link add blocked_by", args: ["issue", "link", "add",
      "INFRA-1", "blocked_by", "INFRA-2"], config: g, status: 0,
     stdout: "INFRA-1 is blocked by INFRA-2\n"},
    {name: "issue link add related", args: ["issue", "link", "add",
      "INFRA-1", "related", "INFRA-2"], config: g, status: 0,
     stdout: "INFRA-1 is related to INFRA-2\n"},
    {name: "issue link add duplicate_of", args: ["issue", "link", "add",
      "INFRA-1", "duplicate_of", "INFRA-2"], config: g, status: 0,
     stdout: "INFRA-1 is a duplicate of INFRA-2\n"},
    {name: "issue link add duplicated_by", args: ["issue", "link", "add",
      "INFRA-1", "duplicated_by", "INFRA-2"], config: g, status: 0,
     stdout: "INFRA-1 is duplicated by INFRA-2\n"},
    {name: "issue link add json", args: ["issue", "link", "add", "INFRA-1",
      "related", "INFRA-2", "--json"], config: g, status: 0},
    {name: "issue link add json first", args: ["--json", "issue", "link",
      "add", "INFRA-1", "blocks", "INFRA-2"], config: g, status: 0},
    {name: "issue link add encoded identifier", args: ["issue", "link",
      "add", "a/b-1", "blocks", "INFRA-2"], config: g, status: 1,
     stderr: "hprb: Issue not found (HTTP 404)\n"},
    {name: "issue link add unknown type", args: ["issue", "link", "add",
      "INFRA-1", "blocked-by", "INFRA-2"], config: g, status: 2,
     stderr: "hprb: #{LINK_ADD_USAGE}"},
    {name: "issue link add missing other", args: ["issue", "link", "add",
      "INFRA-1", "blocks"], config: g, status: 2,
     stderr: "hprb: #{LINK_ADD_USAGE}"},
    {name: "issue link add missing all", args: ["issue", "link", "add"],
     config: g, status: 2, stderr: "hprb: #{LINK_ADD_USAGE}"},
    {name: "issue link add extra argument", args: ["issue", "link", "add",
      "INFRA-1", "blocks", "INFRA-2", "X-3"], config: g, status: 2,
     stderr: "hprb: unexpected argument: X-3\n"},
    {name: "issue link add self", args: ["issue", "link", "add", "INFRA-1",
      "blocks", "INFRA-1"], config: g, status: 1,
     stderr: "hprb: Issue cannot link to itself\n"},
    {name: "issue link add unknown issue", args: ["issue", "link", "add",
      "NOPE-9", "blocks", "INFRA-2"], config: g, status: 1,
     stderr: "hprb: Issue not found (HTTP 404)\n"},
    {name: "issue link add no config", args: ["issue", "link", "add",
      "INFRA-1", "blocks", "INFRA-2"], status: 1},
    {name: "issue link add bad shape", args: ["issue", "link", "add",
      "INFRA-1", "blocks", "INFRA-2"],
     config: saved.call(h, "bad-shape-token"), status: 1},
    {name: "issue link no subcommand", args: ["issue", "link"], status: 2,
     stderr: "hprb: #{help_text("issue link")}"},
    {name: "issue link unknown subcommand", args: ["issue", "link", "frob"],
     status: 2,
     stderr: "hprb: unknown issue link command: frob\n" \
             "#{help_text("issue link")}"},
    {name: "issue relation stays unknown", args: ["issue", "relation",
      "list"], status: 2,
     stderr: "hprb: unknown issue command: relation\n" \
             "#{help_text("issue")}"},
    {name: "issue start stays unknown", args: ["issue", "start", "INFRA-1"],
     status: 2,
     stderr: "hprb: unknown issue command: start\n" \
             "#{help_text("issue")}"},
    {name: "issue url stays unknown", args: ["issue", "url", "INFRA-1"],
     status: 2,
     stderr: "hprb: unknown issue command: url\n" \
             "#{help_text("issue")}"},
    {name: "label list", args: ["label", "list"], config: g, status: 0,
     stdout: "A\nB, C\n"},
    {name: "label list json", args: ["label", "list", "--json"], config: g,
     status: 0},
    {name: "label list json first", args: ["--json", "label", "list"],
     config: g, status: 0},
    {name: "label list empty", args: ["label", "list"],
     config: saved.call(h, "empty-list-token"), status: 0,
     stdout: "No labels.\n"},
    {name: "label list empty json", args: ["label", "list", "--json"],
     config: saved.call(h, "empty-list-token"), status: 0,
     stdout: "{\"labels\":[]}\n"},
    {name: "label list no config", args: ["label", "list"], status: 1},
    {name: "label list bad shape", args: ["label", "list"],
     config: saved.call(h, "bad-shape-token"), status: 1},
    {name: "label list extra argument", args: ["label", "list", "extra"],
     status: 2, stderr: "hprb: unexpected argument: extra\n"},
    {name: "label create", args: ["label", "create", "New Äpfel"],
     config: g, status: 0, stdout: "New Äpfel\n"},
    {name: "label create json", args: ["label", "create", "New", "--json"],
     config: g, status: 0, stdout: "{\"label\":{\"name\":\"New\"}}\n"},
    {name: "label create json first", args: ["--json", "label", "create",
      "New"], config: g, status: 0},
    {name: "label create exists", args: ["label", "create", "a"],
     config: g, status: 1, stderr: "hprb: Name has already been taken\n"},
    {name: "label create no name", args: ["label", "create"], config: g,
     status: 2, stderr: "hprb: #{usage_text("label create")}"},
    {name: "label create extra argument", args: ["label", "create", "One",
      "Two"], config: g, status: 2,
     stderr: "hprb: unexpected argument: Two\n"},
    {name: "label create no config", args: ["label", "create", "New"],
     status: 1},
    {name: "label create bad shape", args: ["label", "create", "New"],
     config: saved.call(h, "bad-shape-token"), status: 1},
    {name: "label no subcommand", args: ["label"], status: 2,
     stderr: "hprb: #{help_text("label")}"},
    {name: "label unknown subcommand", args: ["label", "frob"], status: 2,
     stderr: "hprb: unknown label command: frob\n" \
             "#{help_text("label")}"},
    {name: "project list", args: ["project", "list"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "project list json", args: ["project", "list", "--json"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "project list json first", args: ["--json", "project", "list"],
     config: saved.call(h, "good-token"), status: 0},
    {name: "project list empty", args: ["project", "list"],
     config: saved.call(h, "empty-list-token"), status: 0},
    {name: "project list empty json", args: ["project", "list", "--json"],
     config: saved.call(h, "empty-list-token"), status: 0},
    {name: "project list extra keys", args: ["project", "list", "--json"],
     config: saved.call(h, "extra-keys-token"), status: 0},
    {name: "project list no config", args: ["project", "list"], status: 1},
    {name: "project list bad shape", args: ["project", "list"],
     config: saved.call(h, "bad-shape-token"), status: 1},
    {name: "project list extra argument",
     args: ["project", "list", "extra"], status: 2,
     stderr: "hprb: unexpected argument: extra\n"},
    {name: "project no subcommand", args: ["project"], status: 2,
     stderr: "hprb: #{help_text("project")}"},
    {name: "project unknown subcommand", args: ["project", "frob"],
     status: 2, stderr: "hprb: unknown project command: frob\n"}
  ] + help_cases + bad_url_cases(g)).reject do |kase|
    Process.euid.zero? && kase[:config_mode] == 0o000
  end
end

def help_cases
  groups = ["gallery", "issue", "issue comment", "issue link", "label",
    "project"]
  paths = Hprb::Help::COMMANDS.map(&:path)
  (groups + paths).map { |path|
    {name: "help #{path}", args: path.split + ["--help"], status: 0,
     stdout: help_text(path)}
  } + [
    {name: "help login reads no stdin", args: ["login", "--help"],
     stdin: "good-token\n", status: 0, stdout: help_text("login")},
    {name: "help short flag", args: ["issue", "list", "-h"], status: 0,
     stdout: help_text("issue list")},
    {name: "help abbreviation", args: ["login", "--hel"], status: 0,
     stdout: help_text("login")},
    {name: "help bundled short flag", args: ["login", "-hx"], status: 0,
     stdout: help_text("login")},
    {name: "help after an unknown word", args: ["issue", "frob", "--help"],
     status: 0, stdout: help_text("issue")}
  ]
end

def bad_url_cases(config)
  kinds = Parity::StubServer::BAD_URLS.keys
  kinds.flat_map do |kind|
    [
      {name: "issue view bad url #{kind}",
       args: ["issue", "view", "URL-#{kind}-1"]},
      {name: "issue list bad url #{kind}",
       args: ["issue", "list", "--json", "--project", "URL-#{kind}"]},
      {name: "issue create bad url #{kind}",
       args: ["issue", "create", "--project", "URL-#{kind}", "--title", "T"]},
      {name: "issue update bad url #{kind}",
       args: ["issue", "update", "URL-#{kind}-1", "--title", "T"]}
    ].map { |kase| kase.merge(config:, status: 1, stdout: "") }
  end + [
    {name: "issue update add label bad url", config:, status: 1,
     args: ["issue", "update", "URL-missing-1", "--add-label", "A"]}
  ]
end

def pty_cases(urls)
  [
    {name: "pty login", args: ["login", "--url", urls[:http]],
     typed: "good-token\n", status: 0, modes: {CONFIG => 0o600}},
    {name: "pty login empty line", args: ["login", "--url", urls[:http]],
     typed: "\n", status: 1}
  ]
end

Dir.mktmpdir("hprb-parity") do |dir|
  tls = Parity::Certs.issue(dir)
  http = Parity::StubServer.new.start
  http6 = Parity::StubServer.new(host: "::1").start
  https = Parity::StubServer.new(tls).start
  servers = [http, http6, https]
  urls = {
    http: "http://127.0.0.1:#{http.port}",
    http6: "http://[::1]:#{http6.port}",
    https: "https://127.0.0.1:#{https.port}",
    dead: "http://127.0.0.1:#{closed_port}"
  }
  home = File.join(dir, "home")
  places = {
    "%HOME%" => home, "%CA%" => File.join(dir, "ca.pem"),
    "%CERTS%" => File.join(dir, "certs")
  }
  kases = cases(urls)
    .map { |kase| kase.merge(kind: :plain) }
  kases += pty_cases(urls).map { |kase| kase.merge(kind: :pty) }
  failures = 0
  kases.each do |kase|
    runner = (kase[:kind] == :pty) ? method(:pty_run) : method(:run)
    ruby = runner.call(RUBY, home, kase, places, servers)
    native = runner.call([NATIVE], home, kase, places, servers)
    problems = pin_problems(kase, ruby, places)
    if ruby == native && problems.empty?
      puts("ok   #{kase[:name]}")
    else
      failures += 1
      puts("FAIL #{kase[:name]}")
      puts("  ruby:   #{ruby.inspect}")
      puts("  native: #{native.inspect}")
      problems.each { |problem| puts("  pin:    #{problem}") }
    end
    puts("     #{ruby.inspect}") if ENV["VERBOSE"]
  end
  servers.each(&:stop)
  puts("#{kases.size - failures}/#{kases.size} cases match")
  exit(failures.zero? ? 0 : 1)
end

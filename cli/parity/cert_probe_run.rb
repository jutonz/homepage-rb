require "open3"
require "tmpdir"
require_relative "certs"
require_relative "stub_server"

probe = ARGV.fetch(0)
ruby_probe = File.expand_path("cert_probe.rb", __dir__)
failures = 0

Dir.mktmpdir("hprb-probe") do |dir|
  https = Parity::StubServer.new(Parity::Certs.issue(dir)).start
  url = "https://127.0.0.1:#{https.port}"
  ca = File.join(dir, "ca.pem")
  trusted_dir = File.join(dir, "certs")
  base = {"PATH" => ENV.fetch("PATH"), "HOME" => dir}
  trusted = "ok user@example.com"
  failed = "error cannot reach #{url}: certificate verify failed"
  runners = [["native", [probe]], ["ruby", ["ruby", ruby_probe]]]
  cases = [
    ["prepare sets the bundle", {}, "prepare",
      "#{trusted} SSL_CERT_FILE=#{ca}"],
    ["skip leaves it unset", {}, "skip", "#{failed} SSL_CERT_FILE="],
    ["user file is kept", {"SSL_CERT_FILE" => "/nonexistent.pem"}, "prepare",
      "#{failed} SSL_CERT_FILE=/nonexistent.pem"],
    ["user dir is kept", {"SSL_CERT_DIR" => trusted_dir}, "prepare",
      "#{trusted} SSL_CERT_FILE="],
    ["empty file counts as unset", {"SSL_CERT_FILE" => ""}, "prepare",
      "#{trusted} SSL_CERT_FILE=#{ca}"],
    ["empty dir counts as unset", {"SSL_CERT_DIR" => ""}, "prepare",
      "#{trusted} SSL_CERT_FILE=#{ca}"]
  ]
  cases.each do |name, extra, mode, expected|
    outputs = runners.map do |kind, cmd|
      out, _err, status = Open3.capture3(
        base.merge(extra), *cmd, url, ca, mode, unsetenv_others: true
      )
      [kind, out.strip, status.exitstatus]
    end
    outputs.each do |kind, out, status|
      next if out == expected && status.zero?
      failures += 1
      puts("FAIL #{name} (#{kind}): #{out.inspect} exit #{status}")
    end
    puts("ok   #{name}") if outputs.all? { |_k, out, _s| out == expected }
  end
  https.stop
end
exit(failures.zero? ? 0 : 1)

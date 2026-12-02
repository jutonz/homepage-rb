require "pty"
require "io/console"
require_relative "../support/harness"

RSpec.describe Hprb::CLI, "token prompt on a terminal" do
  def wait_until(seconds = 5)
    deadline = Time.now + seconds
    sleep(0.01) until yield || Time.now > deadline
  end

  def drain(master)
    master.read_nonblock(4096)
  rescue IO::WaitReadable, Errno::EIO
    ""
  end

  def with_pty
    master, slave = PTY.open
    yield(master, slave)
  ensure
    master&.close
    slave&.close
  end

  it "prompts on stderr, reads with echo off, and ends the prompt line" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        with_pty do |master, slave|
          out = StringIO.new
          err = StringIO.new
          cli = described_class.new({"HOME" => home}, slave, out, err)
          argv = ["login", "--url", Harness.url_of(server)]
          thread = Thread.new { Harness.call(cli, argv) }

          wait_until { err.string.include?("API token: ") && !slave.echo? }
          master.write("good-token\n")
          status = thread.value
          echoed = drain(master)

          expect([status, out.string, err.string, echoed]).to eq([
            0, "Logged in to #{Harness.url_of(server)} as user@example.com\n",
            "API token: \n", ""
          ])
          expect(JSON.parse(File.read(path))["api_token"]).to eq("good-token")
        end
      end
    end
  end

  it "stops with no request when the typed line is empty" do
    Harness.with_home do |home, path|
      Harness.with_server do |server|
        with_pty do |master, slave|
          err = StringIO.new
          cli = described_class.new({"HOME" => home}, slave, StringIO.new, err)
          argv = ["login", "--url", Harness.url_of(server)]
          thread = Thread.new { Harness.call(cli, argv) }

          wait_until { err.string.include?("API token: ") && !slave.echo? }
          master.write("\n")
          status = thread.value

          expect([status, err.string, server.requests, File.exist?(path)])
            .to eq([1, "API token: \nhprb: no API token given\n", [], false])
        end
      end
    end
  end
end

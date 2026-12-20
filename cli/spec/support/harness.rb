require "fileutils"
require "openssl"
require "socket"
require "stringio"
require "timeout"
require "tmpdir"
require_relative "../../lib/hprb/cli"
require_relative "../../parity/certs"
require_relative "../../parity/stub_server"

module Harness
  Outcome = Struct.new(:status, :stdout, :stderr)
  ExitCalled = Class.new(StandardError)

  ProgressLog = Struct.new(:calls) do
    def update(sent, total)
      calls << [sent, total]
    end
  end

  ReadLog = Struct.new(:file, :calls) do
    def read(length, *buffer)
      calls << [length, buffer.size]
      file.read(length, *buffer)
    end
  end

  def self.link(type, identifier, status: "backlog", title: "t")
    Parity::StubServer.link(type, identifier, status, title)
  end

  def self.sub_issue(identifier, status: "backlog", title: "t")
    {"identifier" => identifier, "title" => title, "status" => status}
  end

  def self.created(project)
    "#{project}-42\nURL: #{Parity::StubServer::CREATED_URL}\n"
  end

  def self.updated(issue = Parity::StubServer::ISSUE)
    "#{issue["identifier"]}\nURL: #{issue["url"]}\n"
  end

  def self.call(cli, argv)
    cli.run(argv)
  rescue SystemExit => error
    raise(ExitCalled, "the CLI called exit (status #{error.status})")
  end

  def self.run(argv, env: {}, stdin: "")
    out = StringIO.new
    err = StringIO.new
    cli = Hprb::CLI.new(env, StringIO.new(stdin), out, err)
    Outcome.new(call(cli, argv), out.string, err.string)
  end

  def self.with_home
    Dir.mktmpdir("hprb-spec") do |home|
      yield(home, Hprb::ConfigFile.default_path({"HOME" => home}))
    end
  end

  def self.with_server(tls: nil, host: "127.0.0.1")
    server = Parity::StubServer.new(tls, host:).start
    yield(server)
  ensure
    server&.stop
  end

  def self.with_tls_server
    Dir.mktmpdir("hprb-spec-ca") do |dir|
      context = Parity::Certs.issue(dir)
      with_server(tls: context) do |server|
        yield(server, File.join(dir, "ca.pem"))
      end
    end
  end

  def self.with_raw_server(handler, rcvbuf: nil)
    tcp = TCPServer.new("127.0.0.1", 0)
    tcp.setsockopt(Socket::SOL_SOCKET, Socket::SO_RCVBUF, rcvbuf) if rcvbuf
    thread = Thread.new do
      loop do
        socket = tcp.accept
        handler.call(socket)
        socket.close
      end
    end
    yield(tcp.addr[1])
  ensure
    thread&.kill
    tcp&.close
  end

  def self.canned_reply(status, body)
    lambda do |socket|
      length = 0
      while (line = socket.gets) && line != "\r\n"
        length = line.split(":")[1].to_i if line.downcase.start_with?(
          "content-length"
        )
      end
      socket.read(length)
      socket.write(
        "HTTP/1.1 #{status}\r\nContent-Type: application/json\r\n" \
        "Content-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n" \
        "#{body}"
      )
    end
  end

  def self.read_headers(socket)
    length = 0
    while (line = socket.gets) && line != "\r\n"
      length = line.split(":")[1].to_i if line.downcase.start_with?(
        "content-length"
      )
    end
    length
  end

  def self.stalled_reply
    lambda do |socket|
      socket.read(read_headers(socket))
      sleep(5)
    end
  end

  def self.dropping_mid_body(limit)
    lambda do |socket|
      read_headers(socket)
      socket.read(limit)
      linger = [1, 0].pack("ii")
      socket.setsockopt(Socket::SOL_SOCKET, Socket::SO_LINGER, linger)
    end
  end

  def self.with_reply(status, body)
    with_raw_server(canned_reply(status, body)) do |port|
      yield("http://127.0.0.1:#{port}")
    end
  end

  def self.with_file(name, bytes)
    Dir.mktmpdir("hprb-spec") do |dir|
      path = File.join(dir, name)
      File.binwrite(path, bytes)
      yield(path)
    end
  end

  def self.with_files(files)
    Dir.mktmpdir("hprb-spec") do |dir|
      files.each { |name, bytes| File.binwrite(File.join(dir, name), bytes) }
      yield(dir)
    end
  end

  def self.slow_reply(delay)
    lambda do |socket|
      socket.read(read_headers(socket))
      sleep(delay)
      socket.write(
        "HTTP/1.1 201 Created\r\nContent-Length: 8\r\n" \
        "Connection: close\r\n\r\n{\"id\":5}"
      )
    end
  end

  BLACK_HOLE = "192.0.2.1"

  def self.black_hole?
    Socket.tcp(BLACK_HOLE, 81, connect_timeout: 0.1) { false }
  rescue Errno::ETIMEDOUT
    true
  rescue SystemCallError, SocketError
    false
  end

  def self.allowing_host(host)
    return yield unless defined?(WebMock)
    WebMock.disable_net_connect!(allow_localhost: true, allow: host)
    yield
  ensure
    WebMock.disable_net_connect!(allow_localhost: true) if defined?(WebMock)
  end

  def self.closed_port
    server = TCPServer.new("127.0.0.1", 0)
    port = server.addr[1]
    server.close
    port
  end

  def self.with_env(name, value)
    saved = ENV[name]
    ENV[name] = value
    yield
  ensure
    ENV[name] = saved
  end

  def self.seed(path, text, mode)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, text)
    File.chmod(mode, path)
  end

  def self.seed_config(path, url, token)
    seed(path, JSON.generate({"url" => url, "api_token" => token}), 0o600)
  end

  def self.mode_of(path)
    File.stat(path).mode & 0o777
  end

  def self.url_of(server)
    "http://127.0.0.1:#{server.port}"
  end

  def self.env_for(server, token = "good-token")
    {"HOME" => "/nonexistent", "HPRB_URL" => url_of(server),
     "HPRB_API_TOKEN" => token}
  end

  def self.sent_requests(server)
    server.requests.map do |request|
      [request[:verb], request[:path], request[:body].force_encoding("UTF-8")]
    end
  end
end

RSpec.configure do |config|
  config.define_derived_metadata(
    absolute_file_path: %r{/cli/spec/}
  ) do |metadata|
    metadata[:hprb_cli] = true
  end

  config.around(:each, :hprb_cli) do |example|
    Timeout.timeout(3) { example.run }
  end

  # WebMock replaces Net::HTTP#start and reads the whole request body
  # before it sends, which breaks the streamed upload and real sockets.
  config.around(:each, :hprb_cli) do |example|
    if defined?(WebMock)
      begin
        WebMock.disable!
        example.run
      ensure
        WebMock.enable!
      end
    else
      example.run
    end
  end
end

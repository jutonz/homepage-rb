require_relative "../support/harness"

RSpec.describe Hprb::CLI, "gallery upload" do
  def env_for(url, token = "good-token")
    {"HOME" => "/nonexistent", "HPRB_URL" => url, "HPRB_API_TOKEN" => token}
  end

  def progress(name, last = 10)
    (0..last).map { |k|
      "\rUploading #{name}: #{k * 10}% (0.0 / 0.0 MB)"
    }.join + "\n"
  end

  def uploaded_names(server)
    server.requests.map { |request| request[:body][/filename="([^"]*)"/, 1] }
  end

  def run_upload(url, args, token: "good-token")
    Harness.run(args, env: env_for(url, token))
  end

  it "uploads a file with the saved login and prints its image id" do
    Harness.with_home do |home, config|
      Harness.with_server do |server|
        Harness.seed_config(config, Harness.url_of(server), "good-token")
        Harness.with_files("a.jpg" => "abc") do |dir|
          args = ["gallery", "upload", "--gallery", "7",
            File.join(dir, "a.jpg")]

          outcome = Harness.run(args, env: {"HOME" => home})

          expect(outcome.to_a).to eq(
            [0, "Uploaded a.jpg as image 42\n", progress("a.jpg")]
          )
          expect(server.requests.map { |r| [r[:verb], r[:path]] }).to eq(
            [["POST", "/api/galleries/7/images"]]
          )
        end
      end
    end
  end

  it "uploads several files in order, one request each" do
    Harness.with_server do |server|
      Harness.with_files("a.jpg" => "abc", "b.jpg" => "defg") do |dir|
        args = ["gallery", "upload", "--gallery", "7",
          File.join(dir, "a.jpg"), File.join(dir, "b.jpg")]

        outcome = run_upload(Harness.url_of(server), args)

        expect(outcome.to_a).to eq([
          0, "Uploaded a.jpg as image 42\nUploaded b.jpg as image 43\n",
          progress("a.jpg") + progress("b.jpg")
        ])
        expect(uploaded_names(server)).to eq(["a.jpg", "b.jpg"])
      end
    end
  end

  it "prints one JSON document with --json before the command" do
    Harness.with_server do |server|
      Harness.with_files("a.jpg" => "abc", "b.jpg" => "defg") do |dir|
        args = ["--json", "gallery", "upload", "--gallery", "7",
          File.join(dir, "a.jpg"), File.join(dir, "b.jpg")]

        outcome = run_upload(Harness.url_of(server), args)

        expect(outcome.to_a).to eq([
          0, "{\"images\":[{\"file\":\"a.jpg\",\"id\":42}," \
            "{\"file\":\"b.jpg\",\"id\":43}]}\n",
          progress("a.jpg") + progress("b.jpg")
        ])
      end
    end
  end

  it "prints one JSON document with --json after the command" do
    Harness.with_server do |server|
      Harness.with_files("a.jpg" => "abc") do |dir|
        args = ["gallery", "upload", "--gallery", "7", "--json",
          File.join(dir, "a.jpg")]

        outcome = run_upload(Harness.url_of(server), args)

        expect(outcome.to_a).to eq([
          0, "{\"images\":[{\"file\":\"a.jpg\",\"id\":42}]}\n",
          progress("a.jpg")
        ])
      end
    end
  end

  it "shows a name with quotes, backslashes and accents as it is" do
    name = "q\"b\\100%Ä.jpg"
    Harness.with_server do |server|
      Harness.with_files(name => "abc") do |dir|
        path = File.join(dir, name).b
        args = ["gallery", "upload", "--gallery", "7", path]

        outcome = run_upload(Harness.url_of(server), args)

        expect(outcome.to_a).to eq(
          [0, "Uploaded #{name} as image 42\n", progress(name)]
        )
        expect(server.requests.first[:body]).to include(
          "filename=\"q%22b%5C100%25%C3%84.jpg\"".b
        )
      end
    end
  end

  it "escapes a name with quotes, backslashes and accents in --json" do
    name = "q\"b\\100%Ä.jpg"
    Harness.with_server do |server|
      Harness.with_files(name => "abc") do |dir|
        path = File.join(dir, name).b
        args = ["gallery", "upload", "--gallery", "7", "--json", path]

        outcome = run_upload(Harness.url_of(server), args)

        expect(outcome.stdout).to eq(
          "{\"images\":[{\"file\":\"q\\\"b\\\\100%Ä.jpg\",\"id\":42}]}\n"
        )
      end
    end
  end

  it "stops at a path it cannot read and lists the earlier uploads" do
    Harness.with_server do |server|
      Harness.with_files("a.jpg" => "abc", "c.jpg" => "xyz") do |dir|
        missing = File.join(dir, "b.jpg")
        args = ["gallery", "upload", "--gallery", "7", "--json",
          File.join(dir, "a.jpg"), missing, File.join(dir, "c.jpg")]

        outcome = run_upload(Harness.url_of(server), args)

        expect(outcome.to_a).to eq([
          1, "{\"images\":[{\"file\":\"a.jpg\",\"id\":42}]}\n",
          progress("a.jpg") + "hprb: cannot read #{missing} " \
            "(Errno::ENOENT)\n"
        ])
        expect(uploaded_names(server)).to eq(["a.jpg"])
      end
    end
  end

  it "prints an empty list and only the error when the first path fails" do
    Harness.with_server do |server|
      Harness.with_files("b.jpg" => "abc") do |dir|
        missing = File.join(dir, "a.jpg")
        args = ["gallery", "upload", "--gallery", "7", "--json", missing,
          File.join(dir, "b.jpg")]

        outcome = run_upload(Harness.url_of(server), args)

        expect([outcome.to_a, server.requests]).to eq([
          [1, "{\"images\":[]}\n",
            "hprb: cannot read #{missing} (Errno::ENOENT)\n"],
          []
        ])
      end
    end
  end

  it "stops at a name that is not valid UTF-8 and tries nothing after it" do
    Harness.with_server do |server|
      Harness.with_files("a.jpg" => "abc", "c.jpg" => "xyz") do |dir|
        bad = File.join(dir, "\xFF.jpg".b)
        args = ["gallery", "upload", "--gallery", "7",
          File.join(dir, "a.jpg"), bad, File.join(dir, "c.jpg")]

        outcome = run_upload(Harness.url_of(server), args)

        expect([outcome.status, outcome.stdout, outcome.stderr.b]).to eq([
          1, "Uploaded a.jpg as image 42\n",
          (progress("a.jpg") + "hprb: file name is not valid UTF-8: " \
            "#{bad.b}\n").b
        ])
        expect(uploaded_names(server)).to eq(["a.jpg"])
      end
    end
  end

  it "says the server may have saved the file after a dropped connection" do
    Harness.with_server do |server|
      Harness.with_files("a.jpg" => "abc", "b.jpg" => "defg") do |dir|
        url = Harness.url_of(server)
        args = ["gallery", "upload", "--gallery", "7",
          File.join(dir, "a.jpg"), File.join(dir, "b.jpg")]

        outcome = run_upload(url, args, token: "reset-token")

        expect(outcome.to_a).to eq([
          1, "",
          progress("a.jpg") + "hprb: cannot reach #{url}: connection " \
            "lost; the server may have saved a.jpg. Check gallery 7 " \
            "before you upload it again.\n"
        ])
        expect(uploaded_names(server)).to eq(["a.jpg"])
      end
    end
  end

  it "ends the progress line before the error when the body is cut short" do
    Harness.with_files("big.bin" => "x" * 8_388_608) do |dir|
      Harness.with_raw_server(Harness.dropping_mid_body(65_536)) do |port|
        url = "http://127.0.0.1:#{port}"
        args = ["gallery", "upload", "--gallery", "7",
          File.join(dir, "big.bin")]

        outcome = run_upload(url, args)

        expect([outcome.status, outcome.stdout]).to eq([1, ""])
        expect(outcome.stderr).to start_with(
          "\rUploading big.bin: 0% (0.0 / 8.0 MB)"
        )
        expect(outcome.stderr).to match(Regexp.new(
          "\\A(\\rUploading big\\.bin: \\d+% " \
          "\\(\\d+\\.\\d / 8\\.0 MB\\))+\\n" \
          "hprb: cannot reach #{Regexp.escape(url)}: connection lost; " \
          "the server may have saved big\\.bin\\. Check gallery 7 " \
          "before you upload it again\\.\\n\\z"
        ))
        expect(outcome.stderr).not_to include("100%")
      end
    end
  end

  it "ends the progress line before the error when the file shrinks" do
    Harness.with_server do |server|
      Harness.with_files("a.jpg" => "abc") do |dir|
        path = File.join(dir, "a.jpg")
        allow(File).to receive(:size).and_call_original
        allow(File).to receive(:size).with(path).and_return(10)
        args = ["gallery", "upload", "--gallery", "7", path]

        outcome = run_upload(Harness.url_of(server), args)

        expect(outcome.to_a).to eq([
          1, "",
          progress("a.jpg", 7) + "hprb: a.jpg changed during the upload\n"
        ])
      end
    end
  end

  it "keeps a refused connection plain, with nothing on stderr before it" do
    url = "http://127.0.0.1:#{Harness.closed_port}"
    Harness.with_files("a.jpg" => "abc") do |dir|
      args = ["gallery", "upload", "--gallery", "7",
        File.join(dir, "a.jpg")]

      outcome = run_upload(url, args)

      expect(outcome.to_a).to eq(
        [1, "", "hprb: cannot reach #{url}: connection refused\n"]
      )
    end
  end

  it "prints each message of a 400 reply on its own line" do
    Harness.with_server do |server|
      Harness.with_files("a.jpg" => "abc") do |dir|
        args = ["gallery", "upload", "--gallery", "13",
          File.join(dir, "a.jpg")]

        outcome = run_upload(Harness.url_of(server), args)

        expect(outcome.to_a).to eq([
          1, "",
          progress("a.jpg") + "hprb: File is not an image\n" \
            "hprb: File is too large\n"
        ])
      end
    end
  end

  it "names the gallery for a 404 and encodes its id in the path" do
    Harness.with_server do |server|
      Harness.with_files("a.jpg" => "abc") do |dir|
        args = ["gallery", "upload", "--gallery", "a/b",
          File.join(dir, "a.jpg")]

        outcome = run_upload(Harness.url_of(server), args)

        expect(outcome.to_a).to eq([
          1, "",
          progress("a.jpg") + "hprb: gallery a/b not found (HTTP 404)\n"
        ])
        expect(server.requests.map { |request| request[:path] }).to eq(
          ["/api/galleries/a%2Fb/images"]
        )
      end
    end
  end

  it "reports a rejected token like the other commands" do
    Harness.with_server do |server|
      Harness.with_files("a.jpg" => "abc") do |dir|
        args = ["gallery", "upload", "--gallery", "7",
          File.join(dir, "a.jpg")]

        outcome = run_upload(Harness.url_of(server), args, token: "bad")

        expect(outcome.to_a).to eq([
          1, "",
          progress("a.jpg") + "hprb: Token is missing or invalid " \
            "(HTTP 401)\n"
        ])
      end
    end
  end

  it "reports a 2xx reply that has no integer id" do
    Harness.with_files("a.jpg" => "abc") do |dir|
      args = ["--json", "gallery", "upload", "--gallery", "7",
        File.join(dir, "a.jpg")]

      outcomes = ["{\"id\":\"x\"}", "{\"name\":\"x\"}"].map do |body|
        Harness.with_reply("201 Created", body) do |url|
          outcome = run_upload(url, args)
          [outcome.status, outcome.stdout,
            outcome.stderr.end_with?("hprb: unexpected response from " \
              "#{url}\n")]
        end
      end

      expect(outcomes).to eq([[1, "{\"images\":[]}\n", true]] * 2)
    end
  end

  it "prints a usage error and nothing on stdout, with no request" do
    usage = "hprb: usage: hprb gallery upload --gallery ID FILE...\n"
    Harness.with_server do |server|
      outcomes = [
        ["gallery", "upload"],
        ["gallery", "upload", "--gallery", "7"],
        ["gallery", "upload", "--gallery", "", "a.jpg"],
        ["--json", "gallery", "upload", "a.jpg"],
        ["gallery", "upload", "--json", "--gallery", "7"],
        ["gallery", "upload", "--nope"],
        ["gallery", "upload", "--gallery"]
      ].map { |args| run_upload(Harness.url_of(server), args).to_a }

      expect([outcomes, server.requests]).to eq([
        [[2, "", usage]] * 5 + [
          [2, "", "hprb: invalid option: --nope\n"],
          [2, "", "hprb: missing argument: --gallery\n"]
        ],
        []
      ])
    end
  end

  it "sends no request and prints nothing on stdout when not logged in" do
    Harness.with_server do |server|
      Harness.with_files("a.jpg" => "abc") do |dir|
        env = {"HOME" => "/nonexistent", "HPRB_URL" => Harness.url_of(server)}
        args = ["--json", "gallery", "upload", "--gallery", "7",
          File.join(dir, "a.jpg")]

        outcome = Harness.run(args, env:)

        expect([outcome.to_a, server.requests]).to eq([
          [1, "", "hprb: not logged in; run hprb login\n"], []
        ])
      end
    end
  end
end

require_relative "../support/harness"

RSpec.describe Hprb::CLI, "issue URL" do
  def rejection(server)
    [1, "", "hprb: unexpected response from #{Harness.url_of(server)}\n"]
  end

  def sent(server)
    server.requests.map { |request| [request[:verb], request[:path]] }
  end

  def kinds
    Parity::StubServer::BAD_URLS.keys
  end

  it "rejects every bad URL in a view and prints nothing else" do
    Harness.with_server do |server|
      env = Harness.env_for(server)

      outcomes = kinds.map do |kind|
        Harness.run(["issue", "view", "URL-#{kind}-1"], env:).to_a
      end

      expect(outcomes).to eq([rejection(server)] * kinds.size)
      expect(sent(server)).to eq(
        kinds.map { |kind| ["GET", "/api/issues/URL-#{kind}-1"] }
      )
    end
  end

  %w[missing null].each do |kind|
    it "rejects a list entry whose URL is #{kind}, in text and JSON" do
      Harness.with_server do |server|
        env = Harness.env_for(server)

        outcomes = [[], ["--json"]].map do |flags|
          argv = ["issue", "list", "--project", "URL-#{kind}", *flags]
          Harness.run(argv, env:).to_a
        end

        expect(outcomes).to eq([rejection(server)] * 2)
        expect(sent(server)).to eq(
          [["GET", "/api/issues?project=URL-#{kind}"]] * 2
        )
      end
    end

    it "rejects a created issue whose URL is #{kind}" do
      Harness.with_server do |server|
        argv = ["issue", "create", "--project", "URL-#{kind}", "--title", "T"]

        outcome = Harness.run(argv, env: Harness.env_for(server))

        expect(outcome.to_a).to eq(rejection(server))
        expect(sent(server)).to eq([["POST", "/api/issues"]])
      end
    end

    it "rejects an updated issue whose URL is #{kind}" do
      Harness.with_server do |server|
        argv = ["issue", "update", "URL-#{kind}-1", "--title", "T"]

        outcome = Harness.run(argv, env: Harness.env_for(server))

        expect(outcome.to_a).to eq(rejection(server))
        expect(sent(server)).to eq([["PATCH", "/api/issues/URL-#{kind}-1"]])
      end
    end
  end

  it "prints no row of a list that has one bad entry after a good one" do
    Harness.with_server do |server|
      env = Harness.env_for(server)

      outcomes = [[], ["--json"]].map do |flags|
        argv = ["issue", "list", "--project", "URL-relative-path", *flags]
        Harness.run(argv, env:).to_a
      end

      expect(outcomes).to eq([rejection(server)] * 2)
      expect(server.requests.size).to eq(2)
    end
  end

  it "sends no change after a label read with no URL" do
    Harness.with_server do |server|
      argv = ["issue", "update", "URL-missing-1", "--add-label", "A"]

      outcome = Harness.run(argv, env: Harness.env_for(server))

      expect(outcome.to_a).to eq(rejection(server))
      expect(sent(server)).to eq([["GET", "/api/issues/URL-missing-1"]])
    end
  end

  it "sends no change after a label read with a relative URL" do
    Harness.with_server do |server|
      argv = ["issue", "update", "URL-absolute-path-1", "--remove-label", "A"]

      outcome = Harness.run(argv, env: Harness.env_for(server))

      expect(outcome.to_a).to eq(rejection(server))
      expect(sent(server)).to eq(
        [["GET", "/api/issues/URL-absolute-path-1"]]
      )
    end
  end
end

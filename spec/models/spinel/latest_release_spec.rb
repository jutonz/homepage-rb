require "rails_helper"

RSpec.describe Spinel::LatestRelease do
  describe ".fetch" do
    it "returns the release name from the tag_name field" do
      stub = FakeSpinelRelease.stub.to_return(
        status: 200,
        body: {tag_name: "2026.12.06", name: "Other"}.to_json,
        headers: {"content-type" => "application/json"}
      )

      name = described_class.fetch

      expect(stub).to have_been_requested
      expect(name.to_s).to eql("2026.12.06")
    end

    it "sends the GitHub accept header and no credential" do
      stub = FakeSpinelRelease.latest("2026.12.06")

      described_class.fetch

      expect(stub).to have_been_requested
      expect(
        a_request(:get, FakeSpinelRelease::URL)
          .with(headers: {"Accept" => "application/vnd.github+json"})
      ).to have_been_made.once
      expect(
        a_request(:get, /.*/).with { it.headers.key?("Authorization") }
      ).not_to have_been_made
      expect(
        a_request(:get, /.*/).with { it.uri.query.present? }
      ).not_to have_been_made
    end

    it "raises when GitHub has no release" do
      stub = FakeSpinelRelease.stub.to_return(status: 404, body: "{}")

      expect { described_class.fetch }
        .to raise_error(Faraday::ResourceNotFound)
      expect(stub).to have_been_requested
    end

    it "raises when GitHub fails" do
      stub = FakeSpinelRelease.stub.to_return(status: 503, body: "{}")

      expect { described_class.fetch }
        .to raise_error(Faraday::ServerError)
      expect(stub).to have_been_requested
    end

    it "raises on a redirect" do
      stub = FakeSpinelRelease.stub.to_return(
        status: 301,
        headers: {"location" => "https://api.github.com/elsewhere"}
      )

      expect { described_class.fetch }
        .to raise_error(
          described_class::UnexpectedResponse, "GitHub answered 301"
        )
      expect(stub).to have_been_requested
    end

    it "raises when the connection fails" do
      stub = FakeSpinelRelease.stub.to_raise(Faraday::ConnectionFailed)

      expect { described_class.fetch }
        .to raise_error(Faraday::ConnectionFailed)
      expect(stub).to have_been_requested
    end

    it "raises on a timeout" do
      stub = FakeSpinelRelease.stub.to_raise(Net::ReadTimeout)

      expect { described_class.fetch }
        .to raise_error(Faraday::TimeoutError)
      expect(stub).to have_been_requested
    end

    it "raises when the body is not a JSON object" do
      bodies = ["[]", "\"2026.12.06\"", "null"]

      stub = nil
      bodies.each do |body|
        stub = FakeSpinelRelease.stub.to_return(
          status: 200,
          body:,
          headers: {"content-type" => "application/json"}
        )

        expect { described_class.fetch }
          .to raise_error(
            described_class::UnexpectedResponse,
            "GitHub sent a body that is not an object"
          )
      end
      expect(stub).to have_been_requested.times(bodies.size)
    end

    it "raises when the body is not JSON" do
      stub = FakeSpinelRelease.stub.to_return(
        status: 200,
        body: "not json",
        headers: {"content-type" => "application/json"}
      )

      expect { described_class.fetch }
        .to raise_error(Faraday::ParsingError)
      expect(stub).to have_been_requested
    end

    it "raises when the body has no tag_name" do
      stub = FakeSpinelRelease.stub.to_return(
        status: 200,
        body: {name: "2026.12.06"}.to_json,
        headers: {"content-type" => "application/json"}
      )

      expect { described_class.fetch }
        .to raise_error(Spinel::ReleaseName::Malformed)
      expect(stub).to have_been_requested
    end

    it "raises when the tag_name is not a release name" do
      names = ["v2026.12.06", "2026.1.6", "2026.02.30", ""]

      stub = nil
      names.each do |tag_name|
        stub = FakeSpinelRelease.latest(tag_name)

        expect { described_class.fetch }
          .to raise_error(Spinel::ReleaseName::Malformed)
      end
      expect(stub).to have_been_requested.times(names.size)
    end
  end
end

require_relative "../../parity/host"

RSpec.describe Parity::Host do
  it "uses an address that darwin refuses with no route" do
    expect(described_class.no_route_url("Darwin")).to eq("http://0.0.0.1")
  end

  it "uses a multicast address that Linux refuses with no route" do
    expect(described_class.no_route_url("Linux")).to eq("http://224.0.0.1")
  end

  it "rejects a host with no pinned address" do
    expect { described_class.no_route_url("FreeBSD") }
      .to raise_error(KeyError)
  end
end

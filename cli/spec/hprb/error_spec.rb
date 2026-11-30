require_relative "../support/harness"

RSpec.describe Hprb::Error do
  it "exits 1 by default and keeps its message" do
    error = described_class.new("boom")

    expect([error.message, error.status]).to eq(["boom", 1])
  end

  it "takes the status it is given" do
    error = described_class.new("boom", 7)

    expect(error.status).to eq(7)
  end

  it "is an Error whose status is 2 for a usage mistake" do
    error = Hprb::UsageError.new("bad")

    expect([error.message, error.status, error.is_a?(described_class)])
      .to eq(["bad", 2, true])
  end
end

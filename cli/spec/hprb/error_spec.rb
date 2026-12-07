require_relative "../support/harness"

RSpec.describe Hprb::Error do
  it "takes the status it is given" do
    error = described_class.new("boom", 7)

    expect(error.status).to eq(7)
  end

  it "is an Error whose status is 2 for a usage mistake" do
    error = Hprb::UsageError.new("bad")

    expect([error.message, error.status, error.is_a?(described_class)])
      .to eq(["bad", 2, true])
  end

  it "keeps its messages, joins them and exits 1 for a validation error" do
    error = Hprb::ValidationError.new(["a", "b"])

    expect([error.messages, error.message, error.status,
      error.is_a?(described_class)]).to eq([["a", "b"], "a\nb", 1, true])
  end
end

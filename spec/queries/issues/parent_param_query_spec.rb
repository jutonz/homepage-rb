require "rails_helper"

RSpec.describe Issues::ParentParamQuery, ".call" do
  def call(value, issues: Issue.all)
    described_class.call(issues:, value:)
  end

  it "reports no change for nil" do
    result = call(nil)

    expect(result.change).to be(false)
    expect(result.parent).to be_nil
    expect(result.errors).to eq([])
  end

  it "reports a change to no parent for an empty string" do
    result = call("")

    expect(result.change).to be(true)
    expect(result.parent).to be_nil
    expect(result.errors).to eq([])
  end

  it "finds the Issue by identifier, ignoring the case of the key" do
    issue = create(:issue, project_key: "INFRA")

    result = call("infra-1")

    expect(result.change).to be(true)
    expect(result.parent).to eq(issue)
    expect(result.errors).to eq([])
  end

  it "reports an unknown or malformed identifier" do
    create(:issue, project_key: "INFRA")

    results = ["INFRA-99", "nonsense", " "].map { call(it) }

    expect(results.map(&:errors)).to eq([["Parent not found"]] * 3)
    expect(results.map(&:change)).to eq([false] * 3)
    expect(results.map(&:parent)).to eq([nil] * 3)
  end

  it "reports an Issue outside the given scope" do
    theirs = create(:issue, project_key: "INFRA")

    result = call(theirs.identifier, issues: Issue.none)

    expect(result.errors).to eq(["Parent not found"])
  end

  it "reports a value that is not a string" do
    results = [1, ["INFRA-1"], {"a" => 1}, true, false].map { call(it) }

    expect(results.map(&:errors)).to eq(
      [["Parent must be an Issue identifier"]] * 5
    )
    expect(results.map(&:change)).to eq([false] * 5)
  end
end

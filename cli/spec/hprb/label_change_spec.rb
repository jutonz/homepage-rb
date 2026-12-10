require_relative "../support/harness"

RSpec.describe Hprb::LabelChange do
  def change(add: [], remove: [])
    described_class.new(add, remove)
  end

  it "is empty only when it has no name to add and none to remove" do
    expect([
      change.empty?, change(add: ["a"]).empty?, change(remove: ["a"]).empty?
    ]).to eq([true, false, false])
  end

  it "keeps a name that has a comma as one name" do
    result = change(add: ["B, C"]).apply(["A"])

    expect(result).to eq(["A", "B, C"])
  end

  it "keeps the current spelling when an added name differs in case" do
    result = change(add: ["a"]).apply(["A", "B"])

    expect(result).to eq(["A", "B"])
  end

  it "keeps the first spelling of a name that is added twice" do
    result = change(add: ["x", "X"]).apply(["A"])

    expect(result).to eq(["A", "x"])
  end

  it "removes a name without regard to case and keeps the rest" do
    result = change(remove: ["a"]).apply(["A", "B", "C"])

    expect(result).to eq(["B", "C"])
  end

  it "leaves the names as they are when the name to remove is absent" do
    result = change(remove: ["Z"]).apply(["A", "B"])

    expect(result).to eq(["A", "B"])
  end

  it "leaves no name when the only name is removed" do
    result = change(remove: ["A"]).apply(["A"])

    expect(result).to eq([])
  end

  it "adds and removes in one change" do
    result = change(add: ["C"], remove: ["A"]).apply(["A", "B"])

    expect(result).to eq(["B", "C"])
  end

  it "names the added spelling of a name that is also removed" do
    exact = change(add: ["X"], remove: ["X"]).conflict
    cased = change(add: ["Bug"], remove: ["a", "bUG"]).conflict

    expect([exact, cased]).to eq(["X", "Bug"])
  end

  it "names the first conflicting name" do
    result = change(add: ["a", "b", "c"], remove: ["c", "b"]).conflict

    expect(result).to eq("b")
  end
end

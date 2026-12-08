require "rails_helper"

RSpec.describe Issues::LabelNamesQuery, ".call" do
  it "returns matched labels in name order and reads only" do
    user = create(:user)
    chore = create(:issues_label, user:, name: "Chore")
    bug = create(:issues_label, user:, name: "bug")
    create(:issues_label, user:, name: "Other")
    create(:issues_label, name: "Chore")
    scope = Issues::Label.where(user:)
    count = Issues::Label.count

    result = described_class.call(labels: scope, names: [" CHORE", "Bug"])

    expect(result.labels).to eql([bug, chore])
    expect(result.errors).to eql([])
    expect(Issues::Label.count).to eql(count)
  end

  it "reports each distinct unknown name once, first spelling" do
    user = create(:user)
    known = create(:issues_label, user:, name: "Bug")
    create(:issues_label, name: "Theirs")
    scope = Issues::Label.where(user:)

    result = described_class.call(
      labels: scope, names: ["Bgu", "bug", "BGU", " Theirs ", "Zed"]
    )

    expect(result.labels).to eql([known])
    expect(result.errors).to eql([
      "Unknown Label: Bgu", "Unknown Label: Theirs", "Unknown Label: Zed"
    ])
  end

  it "returns an empty result for no names" do
    user = create(:user)
    create(:issues_label, user:, name: "Bug")

    result = described_class.call(
      labels: Issues::Label.where(user:), names: []
    )

    expect(result.labels).to eql([])
    expect(result.errors).to eql([])
  end

  [
    nil, "Bug", 1, {"a" => 1}, [nil], ["Bug", nil], [{}], [[]],
    [""], ["  "], ["Bgu", 1]
  ].each do |names|
    it "rejects the malformed value #{names.inspect} without a lookup" do
      user = create(:user)
      create(:issues_label, user:, name: "Bug")
      scope = Issues::Label.where(user:)
      allow(scope).to receive(:where).and_call_original

      result = described_class.call(labels: scope, names:)

      expect(result.labels).to eql([])
      expect(result.errors).to eql(["Labels must be an array of names"])
      expect(scope).not_to have_received(:where)
    end
  end
end

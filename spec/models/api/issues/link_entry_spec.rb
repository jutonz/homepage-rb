require "rails_helper"

RSpec.describe Api::Issues::LinkEntry, ".call" do
  it "builds the type and the other issue in the links endpoint shape" do
    other = build_stubbed(
      :issue, project_key: "INFRA", number: 7, title: "Other",
      status: :ready
    )

    entry = described_class.call(type: "blocked_by", other_issue: other)

    expect(entry).to eql({
      type: "blocked_by",
      issue: {identifier: "INFRA-7", title: "Other", status: "ready"}
    })
    expect(entry.keys).to eql(%i[type issue])
    expect(entry[:issue].keys).to eql(%i[identifier title status])
  end
end

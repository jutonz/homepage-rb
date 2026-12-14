require_relative "../../support/fake_import_clis"

RSpec.describe Hprb::LinearImport::StatusMap do
  def status(name, type = "unstarted")
    described_class.call(name, type)
  end

  it "maps the five status names, in any case, to their own status" do
    names = ["Backlog", "ready", "In Progress", "IN REVIEW", "dOnE"]

    expect(names.map { status(it) }).to eq(
      %w[backlog ready in_progress in_review done]
    )
  end

  it "maps Canceled, Cancelled and Duplicate to cancelled" do
    names = ["Canceled", "cancelled", "Duplicate"]

    expect(names.map { status(it) }).to eq(%w[cancelled] * 3)
  end

  it "lets the name win over the type" do
    expect(status("Done", "started")).to eq("done")
  end

  it "maps an unmatched name by its type" do
    types = %w[
      triage backlog unstarted started completed canceled duplicate
    ]

    expect(types.map { status("In QA", it) }).to eq(
      %w[backlog backlog ready in_progress done cancelled cancelled]
    )
  end

  it "falls back to backlog for a type that is not one of the seven" do
    types = ["review", "", nil]

    expect(types.map { status("In QA", it) }).to eq(%w[backlog] * 3)
  end
end

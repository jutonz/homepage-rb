require "rails_helper"

RSpec.describe Issues::IdentifierQuery, ".call" do
  it "finds an issue in any letter case, from the scope only" do
    user = create(:user)
    issue = create(:issue, user:, project_key: "InFra")
    create(:issue, project_key: "InFra")
    scope = Issue.where(user:)

    found = %w[InFra-1 infra-1 INFRA-1].map do |identifier|
      described_class.call(issues: scope, identifier:)
    end

    expect(found).to eql([issue] * 3)
  end

  it "raises for an issue outside the scope" do
    user = create(:user)
    create(:issue, user:, project_key: "INFRA")
    other = create(:issue, project_key: "OTHER")

    unscoped = described_class.call(issues: Issue.all, identifier: "OTHER-1")

    expect(unscoped).to eql(other)
    expect {
      described_class.call(issues: Issue.where(user:), identifier: "OTHER-1")
    }.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "splits at the last hyphen and keeps odd characters" do
    user = create(:user)
    keys = ["In-fra x", "v1.2", "a/b", "50%", "Ümlaut"]
    issues = keys.map { create(:issue, user:, project_key: it) }
    scope = Issue.where(user:)

    found = [
      "In-fra x-1", "v1.2-1", "a/b-1", "50%-1", "ÜMLAUT-1"
    ].map { described_class.call(issues: scope, identifier: it) }

    expect(found).to eql(issues)
  end

  it "raises for a missing number or key" do
    user = create(:user)
    create(:issue, user:, project_key: "INFRA")
    scope = Issue.where(user:)

    found = described_class.call(issues: scope, identifier: "INFRA-1")

    expect(found.identifier).to eql("INFRA-1")
    ["INFRA-2", "NOPE-1"].each do |identifier|
      expect {
        described_class.call(issues: scope, identifier:)
      }.to raise_error(ActiveRecord::RecordNotFound)
    end
  end

  it "raises for each malformed identifier" do
    user = create(:user)
    create(:issue, user:, project_key: "INFRA")
    scope = Issue.where(user:)
    malformed = [
      "INFRA", "-1", "INFRA-", "INFRA-1x", "INFRA-0", "INFRA-01",
      "INFRA-1.json", " INFRA-1", "INFRA-99999999999999", "INFRA-1\n"
    ]

    errors = malformed.map do |identifier|
      described_class.call(issues: scope, identifier:)
    rescue ActiveRecord::RecordNotFound => error
      error.class
    end

    expect(errors).to eql([ActiveRecord::RecordNotFound] * malformed.size)
  end
end

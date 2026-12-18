require "rails_helper"

RSpec.describe Issues::OpenProjectSearchQuery do
  def call(user, query)
    described_class.call(
      projects: Issues::ProjectPolicy.scope_for(user),
      query:
    ).to_a
  end

  it "lists every Project in key order ignoring case, past eight" do
    user = create(:user)
    keys = %w[Z2 GAMMA m1 Beta alpha M0 m2 M3 m4 M5 m6 M7 M8 Z1]
    keys.each { create(:issues_project, user:, key: it) }

    results = [call(user, nil), call(user, ""), call(user, "   ")]

    ordered = %w[alpha Beta GAMMA M0 m1 m2 M3 m4 M5 m6 M7 M8 Z1 Z2]
    expect(results.map { |list| list.map(&:key) }).to eq([ordered] * 3)
  end

  it "orders by the lowercased key in SQL" do
    user = create(:user)

    sql = described_class.call(
      projects: Issues::ProjectPolicy.scope_for(user),
      query: nil
    ).to_sql

    expect(sql).to include("ORDER BY LOWER(issues_projects.key)")
  end

  it "keeps rows that match the key or the name, ignoring case" do
    user = create(:user)
    by_key = create(:issues_project, user:, key: "ALPHA", name: "One")
    by_name = create(:issues_project, user:, key: "ZZ", name: "has alpha in")
    create(:issues_project, user:, key: "OTHER", name: "Nothing")

    results = call(user, "alp")

    expect(results).to eq([by_key, by_name])
  end

  it "matches text in another case than the key or name" do
    user = create(:user)
    lower = create(:issues_project, user:, key: "web", name: "Homepage")
    upper = create(:issues_project, user:, key: "OPS", name: "Infra")

    expect(call(user, "WEB")).to eq([lower])
    expect(call(user, "infra")).to eq([upper])
  end

  it "keeps key order for text that matches several Projects" do
    user = create(:user)
    gamma = create(:issues_project, user:, key: "GAMMA", name: "Web")
    alpha = create(:issues_project, user:, key: "alpha", name: "Webby")
    beta = create(:issues_project, user:, key: "Beta", name: "Cobweb")

    expect(call(user, "web")).to eq([alpha, beta, gamma])
  end

  it "trims spaces around the text" do
    user = create(:user)
    match = create(:issues_project, user:, key: "ALPHA")
    create(:issues_project, user:, key: "BETA")

    expect(call(user, "  alp  ")).to eq([match])
  end

  it "matches a percent sign and an underscore literally" do
    user = create(:user)
    percent = create(:issues_project, user:, key: "Z1", name: "Zebra 50%")
    underscore = create(:issues_project, user:, key: "Z2", name: "Under_score")
    create(:issues_project, user:, key: "Z3", name: "Plain")

    expect(call(user, "%")).to eq([percent])
    expect(call(user, "_")).to eq([underscore])
  end

  it "returns nothing when no Project matches" do
    user = create(:user)
    create(:issues_project, user:, key: "ALPHA")

    expect(call(user, "zzz")).to eq([])
  end

  it "lists only the Projects of the scope's user" do
    me, them = create_pair(:user)
    mine = create(:issues_project, user: me, key: "MINE", name: "Shared")
    create(:issues_project, user: them, key: "THEIRS", name: "Shared")

    expect(call(me, nil)).to eq([mine])
    expect(call(me, "shared")).to eq([mine])
  end
end

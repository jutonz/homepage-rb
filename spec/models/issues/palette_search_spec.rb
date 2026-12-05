require "rails_helper"

RSpec.describe Issues::PaletteSearch do
  def search(user, query)
    described_class.new(
      issues: IssuePolicy.scope_for(user),
      projects: Issues::ProjectPolicy.scope_for(user),
      query:
    )
  end

  it "finds an issue by title ignoring case" do
    user = create(:user)
    match = create(:issue, user:, title: "Fix the LOGIN bug")
    create(:issue, user:, title: "Unrelated")

    result = search(user, "login").issues

    expect(result).to be_an(Array)
    expect(result).to eq([match])
  end

  it "loads each issue's project with the issues" do
    user = create(:user)
    create(:issue, user:, title: "Match")

    result = search(user, "match").issues

    expect(result.map { it.association(:project).loaded? }).to eq([true])
  end

  it "finds an issue by part of its identifier" do
    user = create(:user)
    match = create(:issue, user:, project_key: "INFRA", title: "One")
    create(:issue, user:, project_key: "HOME", title: "Two")

    result = search(user, "nfra-1").issues

    expect(result).to eq([match])
  end

  it "lists an exact identifier first and the rest newest first" do
    user = create(:user)
    project = create(:issues_project, user:, key: "INFRA")
    create_list(:issue, 12, user:, project:)
    ten = project.issues.find_by!(number: 10)
    twelve = project.issues.find_by!(number: 12)
    ten.reposition(target: twelve, side: "before")

    result = search(user, "infra-1").issues

    expect(result.map(&:identifier)).to eq(
      ["INFRA-1", "INFRA-12", "INFRA-11", "INFRA-10"]
    )
  end

  it "limits issues to 8" do
    user = create(:user)
    project = create(:issues_project, user:)
    create_list(:issue, 9, user:, project:, title: "Match")

    result = search(user, "match").issues

    expect(result.size).to eq(8)
  end

  it "finds a project by name or key ignoring case" do
    user = create(:user)
    by_name = create(:issues_project, user:, name: "Homepage", key: "ZZ")
    by_key = create(:issues_project, user:, name: "Other", key: "HOMEX")
    create(:issues_project, user:, name: "Nope", key: "NO")

    result = search(user, "home").projects

    expect(result).to be_an(Array)
    expect(result).to eq([by_name, by_key])
  end

  it "lists projects by name and limits them to 5" do
    user = create(:user)
    %w[F E D C B A].each_with_index do |letter, index|
      create(:issues_project, user:, name: "Proj #{letter}", key: "ZZ#{index}")
    end

    result = search(user, "zz").projects

    expect(result.map(&:name)).to eq(
      ["Proj A", "Proj B", "Proj C", "Proj D", "Proj E"]
    )
  end

  it "never lists another user's records but lists my own" do
    me, them = create_pair(:user)
    mine = create(:issue, user: me, title: "Shared words")
    create(:issue, user: them, title: "Shared words")
    my_project = create(:issues_project, user: me, name: "Shared proj")
    create(:issues_project, user: them, name: "Shared proj two")

    result = search(me, "shared")

    expect(result.issues).to eq([mine])
    expect(result.projects).to eq([my_project])
  end

  it "treats a percent sign as a literal character" do
    user = create(:user)
    match = create(:issue, user:, title: "100% done")
    create(:issue, user:, title: "Other")

    result = search(user, "%").issues

    expect(result).to eq([match])
  end

  it "returns nothing for a blank, spaces-only, or nil query" do
    user = create(:user)
    create(:issue, user:, title: "Something")
    create(:issues_project, user:)

    results = [nil, "", "   "].map { search(user, it) }

    expect(results.map(&:issues)).to eq([[], [], []])
    expect(results.map(&:projects)).to eq([[], [], []])
  end

  it "exposes the stripped query" do
    user = create(:user)

    result = search(user, "  hello ")

    expect(result.query).to eq("hello")
    expect(search(user, nil).query).to eq("")
  end
end

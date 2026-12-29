require "rails_helper"

RSpec.describe Issues::ProjectParamQuery, ".call" do
  it "finds a project by its key, ignoring case" do
    user = create(:user)
    project = create(:issues_project, user:, key: "InFra")
    create(:issues_project, user:, key: "OTHER")

    found = described_class.call(
      projects: Issues::Project.where(user:), param: "INFRA"
    )

    expect(found).to eql(project)
  end

  it "finds a project by its database id when no key matches" do
    user = create(:user)
    project = create(:issues_project, user:, key: "INFRA")

    found = described_class.call(
      projects: Issues::Project.where(user:), param: project.id.to_s
    )

    expect(found).to eql(project)
  end

  it "prefers a project whose key is the digits of another id" do
    user = create(:user)
    other = create(:issues_project, user:, key: "INFRA")
    digits = create(:issues_project, user:, key: other.id.to_s)

    found = described_class.call(
      projects: Issues::Project.where(user:), param: other.id.to_s
    )

    expect(found).to eql(digits)
  end

  it "raises for a key that no project holds" do
    user = create(:user)
    create(:issues_project, user:, key: "INFRA")

    expect do
      described_class.call(
        projects: Issues::Project.where(user:), param: "NOPE"
      )
    end.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "raises for the key of a project out of scope" do
    user = create(:user)
    stranger = create(:issues_project, key: "SECRET")

    expect do
      described_class.call(
        projects: Issues::Project.where(user:), param: stranger.key
      )
    end.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "raises for the database id of a project out of scope" do
    user = create(:user)
    stranger = create(:issues_project)

    expect do
      described_class.call(
        projects: Issues::Project.where(user:), param: stranger.id.to_s
      )
    end.to raise_error(ActiveRecord::RecordNotFound)
  end

  it "does not read a param with digits and a letter as an id" do
    user = create(:user)
    project = create(:issues_project, user:)

    expect do
      described_class.call(
        projects: Issues::Project.where(user:), param: "#{project.id}a"
      )
    end.to raise_error(ActiveRecord::RecordNotFound)
  end
end

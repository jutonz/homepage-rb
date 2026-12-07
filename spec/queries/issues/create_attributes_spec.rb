require "rails_helper"

RSpec.describe Issues::CreateAttributes, ".call" do
  def call(user, **values)
    blanks = {project: nil, title: nil, status: nil, description: nil}
    described_class.call(
      projects: Issues::Project.where(user:), **blanks.merge(values)
    )
  end

  it "builds the attributes from a key, a title, a status and text" do
    user = create(:user)
    project = create(:issues_project, user:, key: "InFra")

    attributes = call(
      user, project: "infra", title: "Fix", status: "done", description: "d"
    )

    expect(attributes).to eql(
      {project:, title: "Fix", status: "done", description: "d"}
    )
  end

  it "leaves out every value that is nil" do
    user = create(:user)

    attributes = call(user, title: "T", status: nil, description: nil)

    expect(attributes).to eql({title: "T"})
  end

  it "keeps a status key" do
    user = create(:user)

    attributes = call(user, status: "in_progress")

    expect(attributes).to eql({status: "in_progress"})
  end

  it "turns a status that is not a key into an empty string" do
    user = create(:user)

    attributes = call(user, status: "In Progress")

    expect(attributes).to eql({status: ""})
  end

  it "keeps an empty status as an empty string" do
    user = create(:user)

    attributes = call(user, status: "")

    expect(attributes).to eql({status: ""})
  end

  it "turns an array status into an empty string" do
    user = create(:user)

    attributes = call(user, status: ["done"])

    expect(attributes).to eql({status: ""})
  end

  it "turns a hash status into an empty string" do
    user = create(:user)

    attributes = call(user, status: {"a" => 1})

    expect(attributes).to eql({status: ""})
  end

  it "turns an array title into an empty string" do
    user = create(:user)

    attributes = call(user, title: ["x"])

    expect(attributes).to eql({title: ""})
  end

  it "turns a hash description into an empty string" do
    user = create(:user)

    attributes = call(user, description: {"a" => 1})

    expect(attributes).to eql({description: ""})
  end

  it "keeps the text of a description as it is" do
    user = create(:user)

    attributes = call(user, description: "a\r\n**b**")

    expect(attributes).to eql({description: "a\r\n**b**"})
  end

  it "finds the project in any letter case" do
    user = create(:user)
    project = create(:issues_project, user:, key: "InFra")

    attributes = call(user, project: "INFRA")

    expect(attributes).to eql({project:})
  end

  it "leaves out a project key that is nil" do
    user = create(:user)

    attributes = call(user, project: nil)

    expect(attributes).to eql({})
  end

  it "leaves out a project key that is blank" do
    user = create(:user)
    create(:issues_project, :infra, user:)

    attributes = call(user, project: " ")

    expect(attributes).to eql({})
  end

  it "leaves out an array project key" do
    user = create(:user)
    create(:issues_project, :infra, user:)

    attributes = call(user, project: ["INFRA"])

    expect(attributes).to eql({})
  end

  it "leaves out a hash project key" do
    user = create(:user)
    create(:issues_project, :infra, user:)

    attributes = call(user, project: {"a" => 1})

    expect(attributes).to eql({})
  end

  it "raises for a project key that does not exist" do
    user = create(:user)

    expect { call(user, project: "NOPE") }.to raise_error(
      Issues::ProjectKeyQuery::UnknownProject, "Project not found"
    )
  end

  it "raises for a project key that another user owns" do
    user = create(:user)
    create(:issues_project, :infra, user:)
    create(:issues_project, key: "SECRET")

    expect { call(user, project: "SECRET") }.to raise_error(
      Issues::ProjectKeyQuery::UnknownProject, "Project not found"
    )
  end
end

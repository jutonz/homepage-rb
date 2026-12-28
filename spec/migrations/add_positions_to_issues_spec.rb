require "rails_helper"
require Rails.root.join("db/migrate/20261203120000_add_positions_to_issues")

RSpec.describe AddPositionsToIssues do
  after do
    Issue.reset_column_information
  end

  def connection
    ActiveRecord::Base.connection
  end

  def migrate(direction)
    ActiveRecord::Migration.suppress_messages do
      described_class.new.public_send(direction)
    end
    Issue.reset_column_information
  end

  def insert_issue(project, title, created_at)
    connection.uncached do
      number = connection.select_value(
        "SELECT COALESCE(MAX(number), 0) + 1 FROM issues " \
        "WHERE project_id = #{project.id}"
      )
      connection.select_value(
        "INSERT INTO issues " \
        "(title, user_id, project_id, number, created_at, updated_at) " \
        "VALUES " \
        "(#{connection.quote(title)}, #{project.user_id}, #{project.id}, " \
        "#{number}, #{connection.quote(created_at)}, " \
        "#{connection.quote(created_at)}) RETURNING id"
      )
    end
  end

  def positions_by_title
    connection.select_rows(
      "SELECT title, position FROM issues ORDER BY title"
    ).to_h
  end

  it "numbers each project's issues from newest to oldest" do
    user = create(:user)
    infra = create(:issues_project, user:)
    web = create(:issues_project, user:)
    migrate(:down)
    insert_issue(infra, "infra-b", Time.utc(2026, 1, 3))
    insert_issue(infra, "infra-a", Time.utc(2026, 1, 2))
    insert_issue(infra, "infra-c", Time.utc(2026, 1, 4))
    insert_issue(web, "web-b", Time.utc(2026, 1, 2))
    insert_issue(web, "web-a", Time.utc(2026, 1, 1))

    migrate(:up)

    expect(positions_by_title).to eq(
      {
        "infra-a" => 3,
        "infra-b" => 2,
        "infra-c" => 1,
        "web-a" => 2,
        "web-b" => 1
      }
    )
  end

  it "breaks a creation time tie with the higher id first" do
    project = create(:issues_project)
    migrate(:down)
    time = Time.utc(2026, 1, 1)
    older_id = insert_issue(project, "zzz first", time)
    newer_id = insert_issue(project, "aaa second", time)
    connection.execute("UPDATE issues SET title = title WHERE id = #{newer_id}")

    migrate(:up)

    rows = connection.select_rows(
      "SELECT id, position FROM issues ORDER BY id"
    )
    expect(rows).to eq([[older_id, 2], [newer_id, 1]])
  end

  it "requires a position and a unique position in each project" do
    migrate(:down)

    migrate(:up)

    column = connection.columns(:issues).find { it.name == "position" }
    constraint = connection.unique_constraints(:issues).find {
      it.name == "issues_project_id_position_unique"
    }
    expect(column.null).to be(false)
    expect(constraint.column).to eq(%w[project_id position])
    expect(constraint.deferrable).to eq(:immediate)
  end

  it "removes the position and its constraint on rollback" do
    project = create(:issues_project)
    issue = create(:issue, user: project.user, project:)

    migrate(:down)

    columns = connection.columns(:issues).map(&:name)
    expect(columns).not_to include("position")
    expect(connection.unique_constraints(:issues).map(&:name))
      .not_to include("issues_project_id_position_unique")
    expect(connection.select_value(
      "SELECT title FROM issues WHERE id = #{issue.id}"
    )).to eq(issue.title)
  end
end

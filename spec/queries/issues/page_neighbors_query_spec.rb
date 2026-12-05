require "rails_helper"

RSpec.describe Issues::PageNeighborsQuery do
  def page_of(project, number, per)
    project.issues.includes(:project).order(:position).page(number).per(per)
  end

  def seed(count = 5)
    project = create(:issues_project, :with_issues, issues_count: count)
    [project, project.issues.order(:position).to_a]
  end

  it "gives only the next id on the first page" do
    project, issues = seed

    result = described_class.call(page: page_of(project, 1, 2))

    expect(result.previous_id).to be_nil
    expect(result.next_id).to eq(issues[2].id)
  end

  it "gives both ids on a middle page" do
    project, issues = seed

    result = described_class.call(page: page_of(project, 2, 2))

    expect(result.previous_id).to eq(issues[1].id)
    expect(result.next_id).to eq(issues[4].id)
  end

  it "gives only the previous id on the last page" do
    project, issues = seed

    result = described_class.call(page: page_of(project, 3, 2))

    expect(result.previous_id).to eq(issues[3].id)
    expect(result.next_id).to be_nil
  end

  it "gives no next id when the page ends at the last row" do
    project, = seed(4)

    result = described_class.call(page: page_of(project, 2, 2))

    expect(result.next_id).to be_nil
  end

  it "gives the last row as next id when the page ends just before it" do
    project, issues = seed(5)

    result = described_class.call(page: page_of(project, 2, 2))

    expect(result.next_id).to eq(issues.last.id)
  end

  it "gives the first row as previous id when the page starts second" do
    project, issues = seed(3)

    result = described_class.call(page: page_of(project, 2, 1))

    expect(result.previous_id).to eq(issues.first.id)
  end

  it "gives no ids when everything fits on one page" do
    project, = seed

    result = described_class.call(page: page_of(project, 1, 20))

    expect([result.previous_id, result.next_id]).to eq([nil, nil])
  end

  it "does not join the project table" do
    project, = seed
    queries = []
    callback = ->(*_args, payload) { queries << payload[:sql] }

    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") do
      described_class.call(page: page_of(project, 2, 2))
    end

    expect(queries).not_to be_empty
    expect(queries.grep(/issues_projects/)).to be_empty
  end
end

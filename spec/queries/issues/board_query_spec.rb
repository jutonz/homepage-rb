require "rails_helper"

RSpec.describe Issues::BoardQuery do
  def seed_project
    user = create(:user)
    [user, create(:issues_project, user:)]
  end

  def instantiated_issues(&)
    loaded = 0
    counter = ->(_name, _start, _finish, _id, payload) {
      loaded += payload[:record_count] if payload[:class_name] == "Issue"
    }
    ActiveSupport::Notifications.subscribed(
      counter, "instantiation.active_record", &
    )
    loaded
  end

  def policy_scope(user, project)
    IssuePolicy.scope_for(user).where(project:)
  end

  describe ".call" do
    it "caps a closed column at 50 and gives a cursor at its last Card" do
      user, project = seed_project
      insert_issues(project, 120, status: "done", prefix: "D")

      result = described_class.call(issues: policy_scope(user, project))

      titles = result.issues.map(&:title)
      expect(titles).to eq((0...50).map { "D#{it}" })
      expect(result.cursors).to eq({"done" => 49})
    end

    it "caps each closed column on its own" do
      user, project = seed_project
      insert_issues(project, 51, status: "done", prefix: "D")
      insert_issues(project, 70, status: "cancelled", prefix: "C", start: 100)

      result = described_class.call(issues: policy_scope(user, project))

      by_status = result.issues.group_by(&:status).transform_values(&:size)
      expect(by_status).to eq({"done" => 50, "cancelled" => 50})
      expect(result.cursors).to eq({"done" => 49, "cancelled" => 149})
    end

    it "gives no cursor to a column of exactly 50" do
      user, project = seed_project
      insert_issues(project, 50, status: "done", prefix: "D")

      result = described_class.call(issues: policy_scope(user, project))

      expect(result.issues.size).to eq(50)
      expect(result.cursors).to eq({})
    end

    it "keeps every open Issue and orders the result by position" do
      user, project = seed_project
      insert_issues(project, 60, status: "backlog", prefix: "B", start: 0)
      insert_issues(project, 60, status: "ready", prefix: "R", start: 1000)
      insert_issues(project, 60, status: "done", prefix: "D", start: 500)

      result = described_class.call(issues: policy_scope(user, project))

      counts = result.issues.group_by(&:status).transform_values(&:size)
      expect(counts).to eq({"backlog" => 60, "ready" => 60, "done" => 50})
      expect(result.issues.map(&:position)).to eq(
        result.issues.map(&:position).sort
      )
    end

    it "caps closed columns interleaved with open Issues by position" do
      user, project = seed_project
      rows = (0...120).map do |i|
        {
          title: "I#{i}", status: i.even? ? "done" : "backlog",
          user_id: user.id, project_id: project.id, number: i + 1,
          position: i
        }
      end
      Issue.insert_all!(rows.reverse)

      result = described_class.call(issues: policy_scope(user, project))

      done = result.issues.select { it.status == "done" }
      expect(done.map(&:title)).to eq((0...100).step(2).map { "I#{it}" })
      expect(result.issues.count { it.status == "backlog" }).to eq(60)
      expect(result.issues.map(&:title)).to eq(
        [*0...100, *(101...120).step(2)].map { "I#{it}" }
      )
      expect(result.cursors).to eq({"done" => 98})
    end

    it "reads only the Cards it shows and one more to find a next page" do
      user, project = seed_project
      insert_issues(project, 120, status: "done", prefix: "D")
      insert_issues(project, 3, status: "ready", prefix: "R", start: 500)
      scope = policy_scope(user, project)

      loaded = instantiated_issues { described_class.call(issues: scope) }

      expect(loaded).to eq(51 + 3)
    end

    it "loads the project and labels of each Issue with the Issues" do
      user, project = seed_project
      insert_issues(project, 3, status: "done", prefix: "D")

      result = described_class.call(issues: policy_scope(user, project))
      statements = sql_during do
        result.issues.each { [it.project.key, it.labels.to_a] }
      end

      expect(result.issues.size).to eq(3)
      expect(statements).to eq([])
    end

    it "gives an empty result for a Project without Issues" do
      user, project = seed_project

      result = described_class.call(issues: policy_scope(user, project))

      expect(result.issues).to eq([])
      expect(result.cursors).to eq({})
    end
  end

  describe ".page" do
    it "starts at the column's top when after is nil" do
      user, project = seed_project
      insert_issues(project, 120, status: "done", prefix: "D")

      result = described_class.page(
        issues: policy_scope(user, project), status: "done", after: nil
      )

      expect(result.issues.map(&:title)).to eq((0...50).map { "D#{it}" })
      expect(result.cursors).to eq({"done" => 49})
    end

    it "pages after the given position and gives a cursor" do
      user, project = seed_project
      insert_issues(project, 120, status: "done", prefix: "D")

      second = described_class.page(
        issues: policy_scope(user, project), status: "done", after: 49
      )

      expect(second.issues.map(&:title)).to eq((50...100).map { "D#{it}" })
      expect(second.cursors).to eq({"done" => 99})
    end

    it "ends the last page without a cursor" do
      user, project = seed_project
      insert_issues(project, 120, status: "done", prefix: "D")

      third = described_class.page(
        issues: policy_scope(user, project), status: "done", after: 99
      )

      expect(third.issues.map(&:title)).to eq((100...120).map { "D#{it}" })
      expect(third.cursors).to eq({})
    end

    it "reads one Issue more than a page holds" do
      user, project = seed_project
      insert_issues(project, 120, status: "done", prefix: "D")
      scope = policy_scope(user, project)

      loaded = instantiated_issues do
        described_class.page(issues: scope, status: "done", after: nil)
      end

      expect(loaded).to eq(51)
    end

    it "leaves no cursor on a page that holds exactly the last 50" do
      user, project = seed_project
      insert_issues(project, 100, status: "done", prefix: "D")

      result = described_class.page(
        issues: policy_scope(user, project), status: "done", after: 49
      )

      expect(result.issues.size).to eq(50)
      expect(result.cursors).to eq({})
    end

    it "serves only the asked status and loads the Issue relations" do
      user, project = seed_project
      insert_issues(project, 60, status: "done", prefix: "D", start: 0)
      insert_issues(project, 5, status: "cancelled", prefix: "C", start: 100)
      insert_issues(project, 5, status: "backlog", prefix: "B", start: 200)

      result = described_class.page(
        issues: policy_scope(user, project), status: "cancelled", after: nil
      )
      statements = sql_during do
        result.issues.each { [it.project.key, it.labels.to_a] }
      end

      expect(result.issues.map(&:title)).to eq((0...5).map { "C#{it}" })
      expect(statements).to eq([])
    end
  end
end

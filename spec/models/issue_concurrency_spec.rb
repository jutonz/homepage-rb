require "rails_helper"

RSpec.describe Issue, "under concurrency" do
  self.use_transactional_tests = false

  def run_threads(count)
    threads = Array.new(count) do |index|
      Thread.new do
        ActiveRecord::Base.connection_pool.with_connection do
          yield(index)
        end
      end
    end
    threads.each(&:join)
  end

  it "keeps every position unique in a project" do
    ConcurrencyUser.purge
    user = create(
      :user,
      email: ConcurrencyUser::EMAIL,
      foreign_id: ConcurrencyUser::FOREIGN_ID
    )
    project = create(:issues_project, :with_issues, user:, issues_count: 5)
    seeded = project.issues.to_a

    begin
      run_threads(8) do |index|
        random = Random.new(index)
        10.times do
          moving, target = seeded.sample(2, random:)
          Issue.find(moving.id).reposition(
            target: Issue.find(target.id),
            side: %w[before after].sample(random:)
          )
        end
        user.issues.new(title: "New #{index}", project:).save_with_number
      end

      positions = project.issues.pluck(:position)
      expect(positions.size).to eq(13)
      expect(positions.uniq.size).to eq(13)
    ensure
      ConcurrencyUser.purge
    end
  end

  it "never lets two parent writes form a loop" do
    ConcurrencyUser.purge
    user = create(
      :user,
      email: ConcurrencyUser::EMAIL,
      foreign_id: ConcurrencyUser::FOREIGN_ID
    )
    project = create(:issues_project, user:)
    first = create(:issue, user:, project:)
    second = create(:issue, user:, project:)
    ready = Queue.new
    slow_validation = Module.new do
      def valid?(*)
        super.tap { sleep(0.2) }
      end
    end

    begin
      results = Array.new(2)
      run_threads(2) do |index|
        mine, other = index.zero? ? [first, second] : [second, first]
        issue = Issue.find(mine.id)
        issue.parent = Issue.find(other.id)
        issue.singleton_class.prepend(slow_validation)
        ready << index
        sleep(0.01) until ready.size == 2
        results[index] = issue.save_with_number
      end

      expect(results).to contain_exactly(true, false)
      parents = Issue.where(id: [first.id, second.id]).pluck(:parent_id)
      expect(parents.compact.size).to eq(1)
    ensure
      ConcurrencyUser.purge
    end
  end
end

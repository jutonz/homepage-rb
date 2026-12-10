# typed: strict

module Todoist
  class RescheduleRollableTasks
    sig { returns(T::Array[Todoist::Api::Tasks::Task]) }
    def self.perform = new.perform

    sig { void }
    def initialize
      @tasks = T.let(
        Todoist::Api::Tasks.rollable,
        T::Array[Todoist::Api::Tasks::Task]
      )
    end

    sig { returns(T::Array[Todoist::Api::Tasks::Task]) }
    def perform
      tasks.map { rescheule_task(it) }
    end

    private

    sig { returns(T::Array[Todoist::Api::Tasks::Task]) }
    attr_reader :tasks

    sig do
      params(task: Todoist::Api::Tasks::Task)
        .returns(Todoist::Api::Tasks::Task)
    end
    def rescheule_task(task)
      due = T.must(task.due)
      tomorrow = (due.date + 1.day).iso8601

      task.update({
        "due_string" => due.string,
        "due_date" => tomorrow
      })
    end
  end
end

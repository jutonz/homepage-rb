# typed: strict
# frozen_string_literal: true

# The shim in sorbet/rbi/shims/todoist_api_tasks.rbi gives a static
# guarantee that rspec cannot see. `bin/srb tc` fails if that shim no
# longer narrows. This file must never load, so it lives under sorbet/.
module TodoistApiTasksTypeAssertions
  extend T::Sig

  sig do
    params(
      task: Todoist::Api::Tasks::Task,
      due: Todoist::Api::Tasks::Due
    ).void
  end
  def self.assertions(task, due)
    T.assert_type!(task.added_at, T.nilable(Time))
    T.assert_type!(task.completed_at, T.nilable(Time))
    T.assert_type!(task.content, String)
    T.assert_type!(task.description, T.nilable(String))
    T.assert_type!(task.due, T.nilable(Todoist::Api::Tasks::Due))
    T.assert_type!(task.id, String)
    T.assert_type!(task.labels, T::Array[String])
    T.assert_type!(task.project_id, String)

    T.assert_type!(due.date, Time)
    T.assert_type!(due.string, String)
    T.assert_type!(due.is_recurring, T::Boolean)
  end
end

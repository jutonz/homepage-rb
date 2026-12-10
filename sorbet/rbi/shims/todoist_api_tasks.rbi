# typed: strict

# Sorbet gives the readers of a `Data.define` no signature. See
# https://github.com/sorbet/sorbet/issues/7272 and ADR-0003. These
# declarations keep `Task` and `Due` a `Data` at runtime.
module Todoist
  module Api
    class Tasks
      class Task
        sig { returns(T.nilable(Time)) }
        def added_at; end

        sig { returns(T.nilable(Time)) }
        def completed_at; end

        sig { returns(String) }
        def content; end

        sig { returns(T.nilable(String)) }
        def description; end

        sig { returns(T.nilable(Todoist::Api::Tasks::Due)) }
        def due; end

        sig { returns(String) }
        def id; end

        sig { returns(T::Array[String]) }
        def labels; end

        sig { returns(String) }
        def project_id; end
      end

      class Due
        sig { returns(Time) }
        def date; end

        sig { returns(String) }
        def string; end

        sig { returns(T::Boolean) }
        def is_recurring; end
      end
    end
  end
end

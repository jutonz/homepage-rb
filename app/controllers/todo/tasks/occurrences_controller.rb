# typed: strict

module Todo
  module Tasks
    class OccurrencesController < ApplicationController
      before_action :ensure_authenticated!
      after_action :verify_authorized

      sig { void }
      def create
        task = find_task
        task_occurrence = authorize(
          task.task_occurrences.build(scheduled_at: Time.current)
        )

        unless task.available_for_scheduling?
          redirect_to(
            todo_room_path(room_id(task)),
            alert: "Task is already scheduled"
          )
          return
        end

        todoist_task = Todoist::Api::Tasks.create(
          content: task.name,
          labels: %w[rollable],
          due_string: "today",
          project_id: Todoist::Api::Projects::CJ_PROJECT_ID
        )

        task_occurrence.todoist_task_id = todoist_task.id
        task_occurrence.save!
        broadcast_task_update(task)

        redirect_to(
          todo_room_path(room_id(task)),
          notice: "Created task :)"
        )
      end

      private

      sig { returns(Todo::Task) }
      def find_task
        Todo::TaskPolicy.scope_for(current_user).find(params[:task_id])
      end

      sig { params(task: Todo::Task).returns(T.untyped) }
      def room_id(task)
        params[:room_id] || task.room_tasks.pick(:room_id)
      end

      sig { params(task: Todo::Task).void }
      def broadcast_task_update(task)
        task.rooms.each do |room|
          Turbo::StreamsChannel.broadcast_replace_to(
            "room_#{room.id}",
            target: "task_#{task.id}",
            partial: "todo/rooms/task_card",
            locals: {task: task, room: room}
          )
        end
      end
    end
  end
end

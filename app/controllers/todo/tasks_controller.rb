# typed: strict

module Todo
  class TasksController < ApplicationController
    before_action :ensure_authenticated!
    after_action :verify_authorized

    sig { void }
    def index
      authorize Todo::Task
      @tasks = T.let(
        Todo::TaskPolicy.scope_for(current_user),
        T.nilable(ActiveRecord::Relation)
      )
    end

    sig { void }
    def new
      @task = T.let(
        authorize(current_user.todo_tasks.build(task_params)),
        T.nilable(Todo::Task)
      )
    end

    sig { void }
    def create
      task = authorize(current_user.todo_tasks.new(task_params))
      @task = T.let(task, T.nilable(Todo::Task))

      if task.save
        redirect_to(todo_tasks_path, notice: "Created task")
      else
        render :new, status: :unprocessable_content
      end
    end

    sig { void }
    def show
      @task = authorize(find_task)
    end

    sig { void }
    def edit
      @task = authorize(find_task)
    end

    sig { void }
    def update
      task = authorize(find_task)
      @task = task

      if task.update(task_params)
        redirect_to(todo_task_path(task), notice: "Updated task")
      else
        render :edit, status: :unprocessable_content
      end
    end

    sig { void }
    def destroy
      authorize(find_task).destroy
      redirect_to(todo_tasks_path, notice: "Deleted task")
    end

    private

    sig { returns(ActionController::Parameters) }
    def task_params
      params.fetch(:todo_task, {}).permit(:name, room_ids: []).tap do |p|
        if (room_ids = p[:room_ids]).present?
          p[:room_ids] =
            current_user
              .todo_rooms
              .where(id: room_ids)
              .pluck(:id)
        end
      end
    end

    sig { returns(Todo::Task) }
    def find_task
      Todo::TaskPolicy.scope_for(current_user).find(params[:id])
    end
  end
end

require "rails_helper"

RSpec.describe Todo::Tasks::OccurrencesController do
  describe "#create" do
    it "creates a task and redirects" do
      api_task = build(:todoist_api_task)
      mock = TodoistApiMocks.mock_tasks_create(api_task)
      task = create(:todo_task, :with_room)
      room_id = task.room_ids.first
      login_as(task.user)

      post(todo_task_occurrence_path(task, room_id:))

      expect(response).to redirect_to(todo_room_path(room_id))
      expect(mock).to have_been_requested
    end

    it "redirects to the task's first room_id if none is supplied" do
      api_task = build(:todoist_api_task)
      mock = TodoistApiMocks.mock_tasks_create(api_task)
      task = create(:todo_task, :with_room)
      room_id = task.room_ids.first
      login_as(task.user)

      post(todo_task_occurrence_path(task))

      expect(response).to redirect_to(todo_room_path(room_id))
      expect(mock).to have_been_requested
    end

    it "persists the occurrence and sets a notice" do
      api_task = build(:todoist_api_task)
      TodoistApiMocks.mock_tasks_create(api_task)
      task = create(:todo_task, :with_room)
      login_as(task.user)

      post(todo_task_occurrence_path(task))

      expect(task.task_occurrences.pluck(:todoist_task_id))
        .to eq([api_task.id])
      expect(flash[:notice]).to eq("Created task :)")
    end

    it "broadcasts the updated task card to its rooms" do
      api_task = build(:todoist_api_task)
      TodoistApiMocks.mock_tasks_create(api_task)
      task = create(:todo_task, :with_room)
      room_id = task.room_ids.first
      login_as(task.user)

      expect { post(todo_task_occurrence_path(task)) }
        .to have_broadcasted_to("room_#{room_id}").at_least(2).times
    end

    it "does not schedule a task that is already scheduled" do
      task = create(:todo_task, :with_room)
      create(:todo_task_occurrence, todo_task: task)
      room_id = task.room_ids.first
      login_as(task.user)

      post(todo_task_occurrence_path(task, room_id:))

      expect(response).to redirect_to(todo_room_path(room_id))
      expect(flash[:alert]).to eq("Task is already scheduled")
      expect(task.task_occurrences.count).to eq(1)
    end

    it "returns 404 when creating occurrence for task not owned by current user" do
      task = create(:todo_task, :with_room)
      other_user = create(:user)
      login_as(other_user)

      post(todo_task_occurrence_path(task))

      expect(response).to have_http_status(:not_found)
    end

    it "requires authentication" do
      task = create(:todo_task, :with_room)

      post(todo_task_occurrence_path(task))

      expect(response).to redirect_to(new_session_path)
    end
  end
end

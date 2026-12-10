require "rails_helper"

RSpec.describe Api::Webhooks::TodoistController do
  def stub_secret(secret = "s3cret")
    allow(Rails.application.credentials)
      .to receive(:todoist)
      .and_return(double(client_secret: secret))
    secret
  end

  def signature_for(body, secret)
    digest = OpenSSL::HMAC.hexdigest("sha256", secret, body)
    Base64.strict_encode64([digest].pack("H*"))
  end

  def post_event(event_name, todoist_task_id, signature: nil)
    secret = stub_secret
    body = {
      event_name:,
      event_data: {id: todoist_task_id}
    }.to_json
    headers = {
      "CONTENT_TYPE" => "application/json",
      "X-Todoist-Hmac-SHA256" => signature || signature_for(body, secret)
    }
    post(api_webhooks_todoist_path, params: body, headers:)
  end

  describe "#create" do
    it "completes a scheduled occurrence" do
      occurrence = create(:todo_task_occurrence)

      post_event("item:completed", occurrence.todoist_task_id)

      expect(response).to have_http_status(:ok)
      expect(occurrence.reload).to be_completed
    end

    it "reopens a completed occurrence" do
      occurrence = create(:todo_task_occurrence, :completed)

      post_event("item:uncompleted", occurrence.todoist_task_id)

      expect(response).to have_http_status(:ok)
      expect(occurrence.reload.completed_at).to be_nil
    end

    it "broadcasts to each room of the task" do
      task = create(:todo_task, :with_room)
      occurrence = create(:todo_task_occurrence, todo_task: task)
      allow(Turbo::StreamsChannel).to receive(:broadcast_replace_to)

      post_event("item:completed", occurrence.todoist_task_id)

      expect(Turbo::StreamsChannel)
        .to have_received(:broadcast_replace_to)
        .at_least(:once)
        .with("room_#{task.room_ids.first}", hash_including(
          target: "task_#{task.id}"
        ))
    end

    it "ignores unknown events" do
      occurrence = create(:todo_task_occurrence)

      post_event("item:added", occurrence.todoist_task_id)

      expect(response).to have_http_status(:ok)
      expect(occurrence.reload).not_to be_completed
    end

    it "ignores a completion for an unknown task" do
      post_event("item:completed", "missing")

      expect(response).to have_http_status(:ok)
    end

    it "rejects a bad signature" do
      occurrence = create(:todo_task_occurrence)

      post_event(
        "item:completed",
        occurrence.todoist_task_id,
        signature: "bad"
      )

      expect(response).to have_http_status(:unauthorized)
      expect(occurrence.reload).not_to be_completed
    end
  end
end

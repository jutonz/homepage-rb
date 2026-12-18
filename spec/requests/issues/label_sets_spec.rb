require "rails_helper"

RSpec.describe Issues::LabelSetsController do
  describe "update" do
    it "sets the Labels to the sent ids and streams only the pills" do
      user = create(:user)
      issue = create(:issue, :with_labels, user:)
      aardvark = create(:issues_label, user:, name: "Aardvark")
      bug = user.issues_labels.find_by!(name: "Bug")
      login_as(user)

      patch(
        issue_label_set_path(issue),
        params: {label_ids: ["", aardvark.id, bug.id]},
        headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:ok)
      expect(response.body.scan("<turbo-stream").size).to eq(1)
      expect(response.body).to include('target="issue_labels"')
      expect(response.body.index("Aardvark"))
        .to be < response.body.index("Bug")
      expect(response.body).not_to include("Chore")
      expect(issue.reload.labels.map(&:name)).to eq(%w[Aardvark Bug])
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "sends a Live update for the Issue page after a save" do
      user = create(:user)
      issue = create(:issue, user:)
      mine = create(:issues_label, user:, name: "Mine")
      login_as(user)

      patch(
        issue_label_set_path(issue),
        params: {label_ids: [mine.id]},
        headers: turbo_stream_headers
      )

      updates = live_updates(user)
      expect(updates.map { it["action"] })
        .to eq(%w[place_card replace replace update])
      expect(updates.last["target"])
        .to eq(Issues::PropertiesPanelComponent.container_id(issue))
      expect(updates.last.card).to have_panel_label("Mine")
      expect(updates.first.card).to have_text("Mine")
    end

    it "sends a Live update that shows None when all Labels go" do
      user = create(:user)
      issue = create(:issue, :with_labels, user:)
      login_as(user)

      patch(
        issue_label_set_path(issue),
        params: {label_ids: [""]},
        headers: turbo_stream_headers
      )

      panel = live_updates(user).last.card
      expect(panel).to have_css("#issue_labels", text: "None")
      expect(panel).to have_no_css("#issue_labels li")
    end

    it "saves the Labels and answers when the broadcast raises" do
      user = create(:user)
      issue = create(:issue, user:)
      mine = create(:issues_label, user:)
      login_as(user)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      patch(
        issue_label_set_path(issue),
        params: {label_ids: [mine.id]},
        headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:ok)
      expect(issue.reload.labels).to eq([mine])
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{issue.id} broadcast failed: cable down")
    end

    it "detaches every Label for only the blank id and shows None" do
      user = create(:user)
      issue = create(:issue, :with_labels, user:)
      login_as(user)

      patch(
        issue_label_set_path(issue),
        params: {label_ids: [""]},
        headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("None")
      expect(issue.reload.labels).to be_empty
      expect(Issues::Label.where(user:).count).to eq(2)
    end

    it "detaches every Label when label_ids is missing" do
      user = create(:user)
      issue = create(:issue, :with_labels, user:)
      login_as(user)

      patch(issue_label_set_path(issue), headers: turbo_stream_headers)

      expect(response).to have_http_status(:ok)
      expect(response.body).to include("None")
      expect(issue.reload.labels).to be_empty
    end

    it "attaches only the user's Label and drops another user's id" do
      user = create(:user)
      issue = create(:issue, user:)
      mine = create(:issues_label, user:, name: "Mine")
      foreign = create(:issues_label)
      login_as(user)

      patch(
        issue_label_set_path(issue),
        params: {label_ids: [mine.id, foreign.id]},
        headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:ok)
      expect(issue.reload.labels).to eq([mine])
      expect(foreign.issue_labels).to be_empty
    end

    it "ignores an id that matches no Label" do
      user = create(:user)
      issue = create(:issue, user:)
      mine = create(:issues_label, user:)
      login_as(user)

      patch(
        issue_label_set_path(issue),
        params: {label_ids: [mine.id, 0]},
        headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:ok)
      expect(issue.reload.labels).to eq([mine])
    end

    it "answers 404 for another user's Issue and changes nothing" do
      user = create(:user)
      issue = create(:issue, :with_labels)
      login_as(user)

      patch(
        issue_label_set_path(issue),
        params: {label_ids: [""]},
        headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:not_found)
      expect(issue.reload.labels.size).to eq(2)
    end

    it "redirects a signed-out visitor to sign-in and changes nothing" do
      issue = create(:issue, :with_labels)

      patch(
        issue_label_set_path(issue),
        params: {label_ids: [""]},
        headers: turbo_stream_headers
      )

      expect(response).to redirect_to(new_session_path)
      expect(issue.reload.labels.size).to eq(2)
    end

    it "redirects an HTML request to the Issue page" do
      user = create(:user)
      issue = create(:issue, :with_labels, user:)
      login_as(user)

      patch(issue_label_set_path(issue), params: {label_ids: [""]})

      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(issue_path(issue))
      expect(issue.reload.labels).to be_empty
    end

    it "alerts and keeps the Labels when the Issue cannot save" do
      user = create(:user)
      issue = create(:issue, :with_labels, user:)
      issue.update_column(:title, "")
      login_as(user)

      patch(
        issue_label_set_path(issue),
        params: {label_ids: [""]},
        headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(issue_path(issue))
      expect(flash[:alert]).to eq("The Labels did not change.")
      expect(issue.reload.labels.size).to eq(2)
      expect(live_updates(user)).to be_empty
    end
  end
end

require "rails_helper"

RSpec.describe Issues::StatusesController do
  describe "update" do
    it "answers 204 and saves the status for a Turbo request" do
      issue = create(:issue)
      login_as(issue.user)

      patch(
        issue_status_path(issue),
        params: {status: "done"},
        headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:no_content)
      expect(response.body).to be_empty
      expect(issue.reload.status).to eq("done")
      expect(live_update_actions(issue.user))
        .to eq(LiveUpdates::ALL_ACTIONS + %w[append])
    end

    it "puts an Issue that closes first, with one status entry" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue, middle, top = create_list(:issue, 3, user:, project:)
      login_as(user)

      patch(issue_status_path(issue), params: {status: "done"})

      expect(project.issues.order(:position)).to eq([issue, top, middle])
      expect(Issues::ActivityEntry.where(issue:, kind: "status_changed").size)
        .to eq(1)
    end

    it "keeps the place of an Issue that reopens" do
      user = create(:user)
      project = create(:issues_project, user:)
      issue = create(:issue, user:, project:, status: :done)
      other = create(:issue, user:, project:)
      position = issue.position
      login_as(user)

      patch(issue_status_path(issue), params: {status: "ready"})

      expect(issue.reload).to have_attributes(status: "ready", position:)
      expect(project.issues.order(:position)).to eq([other, issue])
    end

    it "answers 422 with an alert stream for a refused Turbo request" do
      issue = create(:issue)
      login_as(issue.user)

      patch(
        issue_status_path(issue),
        params: {status: "bogus"},
        headers: turbo_stream_headers
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(alert_stream).to eq(
        ["append", "flash-stack-alert", "The status did not change."]
      )
      expect(issue.reload.status).to eq("backlog")
    end

    it "changes the status, records one entry and redirects" do
      issue = create(:issue)
      bystander = create(:issue, user: issue.user, status: :ready)
      login_as(issue.user)

      patch(issue_status_path(issue), params: {status: "in_progress"})

      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(issue_path(issue))
      expect(flash[:alert]).to be_nil
      expect(issue.reload.status).to eq("in_progress")
      expect(bystander.reload.status).to eq("ready")
      entry = Issues::ActivityEntry.sole
      expect(entry.issue_id).to eq(issue.id)
      expect([entry.kind, entry.from_value, entry.to_value])
        .to eq(["status_changed", "Backlog", "In Progress"])
      expect(live_update_actions(issue.user))
        .to eq(LiveUpdates::ALL_ACTIONS + %w[append])
      append = timeline_appends(issue.user).sole
      expect(append["target"]).to eq(Issues::TimelineComponent.list_id(issue))
      expect(append.card).to have_css(
        "li##{ActionView::RecordIdentifier.dom_id(entry)}",
        text: "Changed the status"
      )
      update = card_update(issue.user)
      expect(update["target"])
        .to eq(Issues::BoardComponent.column_id(issue.project, "in_progress"))
      expect(panel_update(issue.user)["target"])
        .to eq(Issues::PropertiesPanelComponent.container_id(issue))
      expect(panel_update(issue.user).card)
        .to have_panel_status("In Progress")
    end

    it "unblocks the Cards that a Cancelled blocker released" do
      user = create(:user)
      project = create(:issues_project, user:)
      blocker = create(:issue, user:, project:, status: :ready)
      waits = create(:issue, user:, project:)
      create(:issues_link, source_issue: blocker, target_issue: waits)
      login_as(user)

      patch(issue_status_path(blocker), params: {status: "cancelled"})

      expect(response).to have_http_status(:see_other)
      expect(updated_card(user, waits).card)
        .to have_css("##{Issues::IssueCardComponent.target_id(waits)}")
      expect(updated_card(user, waits).card)
        .to have_no_css("[data-role=blocked-indicator]", visible: :all)
    end

    it "updates the Parent's ring when a Sub-issue status changes" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:)
      login_as(user)

      patch(issue_status_path(child), params: {status: "done"})

      expect(response).to have_http_status(:see_other)
      update = updated_card(user, parent)
      expect(update.card).to have_css(
        "[data-role=sub-issue-progress-arc]", visible: :all
      )
      expect(sub_issues_updates(user, parent).sole.card)
        .to have_css("section", text: "1 of 1 closed")
    end

    it "counts a Cancelled Sub-issue as closed in the Parent's list" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:)
      login_as(user)

      patch(issue_status_path(child), params: {status: "cancelled"})

      expect(sub_issues_updates(user, parent).sole.card)
        .to have_css("section", text: "1 of 1 closed")
    end

    it "lowers the closed count when a Done Sub-issue reopens" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:, status: :done)
      login_as(user)

      patch(issue_status_path(child), params: {status: "in_progress"})

      expect(sub_issues_updates(user, parent).sole.card)
        .to have_css("section", text: "0 of 1 closed")
    end

    it "keeps the saved status and redirects when the broadcast raises" do
      issue = create(:issue)
      login_as(issue.user)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      patch(issue_status_path(issue), params: {status: "done"})

      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(issue_path(issue))
      expect(flash[:alert]).to be_nil
      expect(issue.reload.status).to eq("done")
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{issue.id} broadcast failed: cable down")
    end

    it "keeps the saved status and redirects when the append fails" do
      issue = create(:issue)
      login_as(issue.user)
      allow(Turbo::StreamsChannel).to receive(:broadcast_append_to)
        .and_raise(RuntimeError, "cable down")
      allow(Rails.logger).to receive(:warn)

      patch(issue_status_path(issue), params: {status: "done"})

      expect(response).to redirect_to(issue_path(issue))
      expect(flash[:alert]).to be_nil
      expect(issue.reload.status).to eq("done")
      expect(Issues::ActivityEntry.sole.kind).to eq("status_changed")
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{issue.id} broadcast failed: cable down")
    end

    it "shows the new pill and the entry on the Issue page" do
      issue = create(:issue)
      login_as(issue.user)

      patch(issue_status_path(issue), params: {status: "done"})
      follow_redirect!

      expect(page).to have_css("aside", text: "Done")
      expect(page).to have_css("#issue_timeline", text: "Backlog")
      expect(page).to have_css("#issue_timeline", text: "Done")
      expect(page).to have_no_css("[data-flash-type]")
    end

    it "keeps the status and writes no entry for the same status" do
      issue = create(:issue, status: :ready)
      login_as(issue.user)

      patch(issue_status_path(issue), params: {status: "ready"})

      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(issue_path(issue))
      expect(issue.reload.status).to eq("ready")
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "answers 400 for a blank status" do
      issue = create(:issue)
      login_as(issue.user)

      patch(issue_status_path(issue), params: {status: ""})

      expect(response).to have_http_status(:bad_request)
      expect(issue.reload.status).to eq("backlog")
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "answers 400 for an array status" do
      issue = create(:issue)
      login_as(issue.user)

      patch(issue_status_path(issue), params: {status: %w[done]})

      expect(response).to have_http_status(:bad_request)
      expect(issue.reload.status).to eq("backlog")
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "answers 400 for a hash status" do
      issue = create(:issue)
      login_as(issue.user)

      patch(issue_status_path(issue), params: {status: {key: "done"}})

      expect(response).to have_http_status(:bad_request)
      expect(issue.reload.status).to eq("backlog")
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "alerts for a JSON number status" do
      issue = create(:issue)
      login_as(issue.user)

      patch(
        issue_status_path(issue),
        params: {status: 5}.to_json,
        headers: {"CONTENT_TYPE" => "application/json"}
      )

      expect(response).to redirect_to(issue_path(issue))
      expect(flash[:alert]).to eq("The status did not change.")
      expect(issue.reload.status).to eq("backlog")
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "alerts for a string that is not a status key" do
      issue = create(:issue)
      login_as(issue.user)

      patch(issue_status_path(issue), params: {status: "bogus"})

      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(issue_path(issue))
      expect(flash[:alert]).to eq("The status did not change.")
      follow_redirect!
      expect(page).to have_css(
        "[data-flash-type='alert']", text: "The status did not change."
      )
      expect(issue.reload.status).to eq("backlog")
      expect(live_updates(issue.user)).to be_empty
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "alerts for a status label, which is not a key" do
      issue = create(:issue)
      login_as(issue.user)

      patch(issue_status_path(issue), params: {status: "In Review"})

      expect(response).to redirect_to(issue_path(issue))
      expect(flash[:alert]).to eq("The status did not change.")
      expect(issue.reload.status).to eq("backlog")
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "answers 404 for another user's Issue" do
      theirs = create(:issue)
      login_as(create(:user))

      patch(issue_status_path(theirs), params: {status: "done"})

      expect(response).to have_http_status(:not_found)
      expect(theirs.reload.status).to eq("backlog")
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "sends a signed-out visitor to sign in and changes nothing" do
      issue = create(:issue)

      patch(issue_status_path(issue), params: {status: "done"})

      expect(response).to redirect_to(new_session_path)
      expect(issue.reload.status).to eq("backlog")
      expect(Issues::ActivityEntry.count).to eq(0)
    end

    it "rolls back and alerts when the entry cannot be saved" do
      issue = create(:issue)
      login_as(issue.user)
      allow(Issues::ActivityEntry).to receive(:create!)
        .and_raise(ActiveRecord::RecordInvalid.new(Issues::ActivityEntry.new))

      patch(issue_status_path(issue), params: {status: "done"})

      expect(response).to have_http_status(:see_other)
      expect(response).to redirect_to(issue_path(issue))
      expect(flash[:alert]).to eq("The status did not change.")
      expect(issue.reload.status).to eq("backlog")
      expect(Issues::ActivityEntry.count).to eq(0)
      expect(live_updates(issue.user)).to be_empty
    end
  end
end

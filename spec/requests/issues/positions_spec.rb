require "rails_helper"

RSpec.describe Issues::PositionsController do
  def order(project)
    project.issues.order(:position).to_a
  end

  def seed(issues_count: 2)
    project = create(:issues_project, :with_issues, issues_count:)
    [project.user, project, order(project)]
  end

  describe "update" do
    it "places the issue before a target above it" do
      user, project, (a, b, c) = seed(issues_count: 3)
      login_as(user)

      patch(issue_position_path(c), params: {target_id: b.id, side: "before"})

      expect(response).to have_http_status(:no_content)
      expect(order(project)).to eq([a, c, b])
    end

    it "places the issue after a target below it" do
      user, project, (a, b, c) = seed(issues_count: 3)
      login_as(user)

      patch(issue_position_path(a), params: {target_id: b.id, side: "after"})

      expect(response).to have_http_status(:no_content)
      expect(order(project)).to eq([b, a, c])
      expect(live_update_actions(user)).to eq(LiveUpdates::ALL_ACTIONS)
      update = card_update(user)
      expect(update["previous-card"])
        .to eq(Issues::IssueCardComponent.target_id(b))
      expect(update.card)
        .to have_css("##{Issues::IssueCardComponent.target_id(a)}")
      expect(panel_update(user)["target"])
        .to eq(Issues::PropertiesPanelComponent.container_id(a))
      expect(panel_update(user).card)
        .to have_panel_status("Backlog")
    end

    it "unblocks the Cards that a drag to Done releases" do
      user = create(:user)
      project = create(:issues_project, user:)
      blocker = create(:issue, user:, project:, status: :ready)
      waits = create(:issue, user:, project:)
      create(:issues_link, source_issue: blocker, target_issue: waits)
      login_as(user)

      patch(issue_position_path(blocker), params: {status: "done"})

      expect(response).to have_http_status(:no_content)
      expect(updated_card(user, waits).card)
        .to have_css("##{Issues::IssueCardComponent.target_id(waits)}")
      expect(updated_card(user, waits).card)
        .to have_no_css("[data-role=blocked-indicator]", visible: :all)
    end

    it "updates the Parent's ring when a drag changes a Sub-issue status" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:)
      target = create(:issue, user:, project:, status: :done)
      login_as(user)

      patch(
        issue_position_path(child),
        params: {target_id: target.id, side: "after", status: "done"}
      )

      expect(response).to have_http_status(:no_content)
      update = updated_card(user, parent)
      expect(update.card).to have_css(
        "[data-role=sub-issue-progress-arc]", visible: :all
      )
      expect(sub_issues_updates(user, parent).sole.card)
        .to have_css("section", text: "1 of 1 closed")
    end

    it "updates the Parent's ring when a drop into an empty column " \
      "closes a Sub-issue" do
      user = create(:user)
      project = create(:issues_project, user:)
      parent = create(:issue, user:, project:)
      child = create(:issue, user:, project:, parent:)
      login_as(user)

      patch(issue_position_path(child), params: {status: "done"})

      expect(response).to have_http_status(:no_content)
      update = updated_card(user, parent)
      expect(update.card).to have_css(
        "[data-role=sub-issue-progress-arc]", visible: :all
      )
    end

    it "keeps the saved order and answers 204 when the broadcast raises" do
      user, project, (a, b, c) = seed(issues_count: 3)
      login_as(user)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      patch(issue_position_path(a), params: {target_id: b.id, side: "after"})

      expect(response).to have_http_status(:no_content)
      expect(order(project)).to eq([b, a, c])
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{a.id} broadcast failed: cable down")
    end

    it "keeps the saved status and answers 204 when a drop broadcast raises" do
      user, _project, (a, *) = seed(issues_count: 1)
      login_as(user)
      raise_on_broadcast
      allow(Rails.logger).to receive(:warn)

      patch(issue_position_path(a), params: {status: "done"})

      expect(response).to have_http_status(:no_content)
      expect(a.reload.status).to eq("done")
      expect(Rails.logger).to have_received(:warn)
        .with("Issue #{a.id} broadcast failed: cable down")
    end

    it "places the issue next to a target that is not adjacent" do
      user, project, (a, b, c) = seed(issues_count: 3)
      login_as(user)

      patch(issue_position_path(a), params: {target_id: c.id, side: "after"})

      expect(order(project)).to eq([b, c, a])
    end

    it "keeps the status and the other project untouched" do
      user, project, (a, b, c) = seed(issues_count: 3)
      other = create(:issues_project, user:)
      bystander = create(:issue, user:, project: other)
      b.update!(status: :done)
      login_as(user)

      patch(issue_position_path(a), params: {target_id: b.id, side: "after"})

      expect(response).to have_http_status(:no_content)
      expect(a.reload.status).to eq("backlog")
      expect(b.reload.status).to eq("done")
      expect(bystander.reload.position).to eq(0)
      expect(order(project)).to eq([b, a, c])
    end

    it "changes the status and places the issue in one request" do
      user, project, (a, b, c) = seed(issues_count: 3)
      other = create(:issues_project, user:)
      bystander = create(:issue, user:, project: other)
      login_as(user)

      patch(
        issue_position_path(a),
        params: {target_id: c.id, side: "after", status: "in_progress"}
      )

      expect(response).to have_http_status(:no_content)
      expect(a.reload.status).to eq("in_progress")
      expect(order(project)).to eq([b, c, a])
      expect(b.reload.status).to eq("backlog")
      expect(bystander.reload.status).to eq("backlog")
      expect(bystander.position).to eq(0)
    end

    it "keeps the dropped place when a drop closes an Issue" do
      user, project, (a, b, c) = seed(issues_count: 3)
      login_as(user)

      patch(
        issue_position_path(c),
        params: {target_id: a.id, side: "after", status: "done"}
      )

      expect(response).to have_http_status(:no_content)
      expect(c.reload.status).to eq("done")
      expect(order(project)).to eq([a, c, b])
    end

    it "accepts a status by its label" do
      user, _project, (a, b) = seed
      login_as(user)

      patch(
        issue_position_path(a),
        params: {target_id: b.id, side: "before", status: "In Review"}
      )

      expect(response).to have_http_status(:no_content)
      expect(a.reload.status).to eq("in_review")
    end

    it "changes only the status when no target or side is given" do
      user, project, (a, b, c) = seed(issues_count: 3)
      positions = [a, b, c].map(&:position)
      login_as(user)

      patch(issue_position_path(b), params: {status: "done"})

      expect(response).to have_http_status(:no_content)
      expect(b.reload.status).to eq("done")
      expect([a, b, c].map { it.reload.position }).to eq(positions)
      expect(a.status).to eq("backlog")
      expect(c.status).to eq("backlog")
      expect(order(project)).to eq([a, b, c])
      expect(live_update_actions(user))
        .to eq(LiveUpdates::ALL_ACTIONS + %w[append])
      update = card_update(user)
      expect(update["target"])
        .to eq(Issues::BoardComponent.column_id(project, "done"))
      expect(update["previous-card"]).to be_nil
      expect(panel_update(user)["target"])
        .to eq(Issues::PropertiesPanelComponent.container_id(b))
      expect(panel_update(user).card)
        .to have_panel_status("Done")
    end

    it "answers 422 for an unknown status and changes nothing" do
      user, project, (a, b) = seed
      login_as(user)

      patch(
        issue_position_path(a),
        params: {target_id: b.id, side: "after", status: "bogus"}
      )
      statuses = [response.status]
      patch(issue_position_path(a), params: {status: "bogus"})
      statuses << response.status

      expect(statuses).to eq([422, 422])
      expect(a.reload.status).to eq("backlog")
      expect(order(project)).to eq([a, b])
    end

    it "answers 422 and keeps the status for a bad target with a status" do
      user, project, (a, b) = seed
      other = create(:issues_project, user:)
      foreign = create(:issue, user:, project: other)
      login_as(user)

      patch(
        issue_position_path(a),
        params: {target_id: foreign.id, side: "after", status: "done"}
      )
      statuses = [response.status]
      patch(
        issue_position_path(a),
        params: {target_id: a.id, side: "after", status: "done"}
      )
      statuses << response.status
      patch(
        issue_position_path(a),
        params: {target_id: b.id, side: "beside", status: "done"}
      )
      statuses << response.status

      expect(statuses).to eq([422, 422, 422])
      expect(a.reload.status).to eq("backlog")
      expect(order(project)).to eq([a, b])
      expect(foreign.reload.position).to eq(0)
    end

    it "answers 404 and keeps the status for another user's records" do
      user, project, (a, b) = seed
      theirs = create(:issue)
      login_as(user)

      patch(
        issue_position_path(a),
        params: {target_id: theirs.id, side: "after", status: "done"}
      )
      statuses = [response.status]
      login_as(user)
      patch(issue_position_path(theirs), params: {status: "done"})
      statuses << response.status
      login_as(user)
      patch(issue_position_path(0), params: {status: "done"})
      statuses << response.status

      expect(statuses).to eq([404, 404, 404])
      expect(a.reload.status).to eq("backlog")
      expect(theirs.reload.status).to eq("backlog")
      expect(order(project)).to eq([a, b])
    end

    it "answers 400 for a status that is blank, a list, a hash or null" do
      user, project, (a, b) = seed
      login_as(user)

      patch(issue_position_path(a), params: {status: ""})
      statuses = [response.status]
      login_as(user)
      patch(issue_position_path(a), params: {status: %w[done]})
      statuses << response.status
      login_as(user)
      patch(issue_position_path(a), params: {status: {x: "done"}})
      statuses << response.status
      login_as(user)
      patch(
        issue_position_path(a),
        params: {status: nil}.to_json,
        headers: {"CONTENT_TYPE" => "application/json"}
      )
      statuses << response.status

      expect(statuses).to eq([400, 400, 400, 400])
      expect(a.reload.status).to eq("backlog")
      expect(order(project)).to eq([a, b])
    end

    it "answers 400 for a status with only a target or only a side" do
      user, project, (a, b) = seed
      login_as(user)

      patch(issue_position_path(a), params: {target_id: b.id, status: "done"})
      statuses = [response.status]
      login_as(user)
      patch(issue_position_path(a), params: {side: "after", status: "done"})
      statuses << response.status

      expect(statuses).to eq([400, 400])
      expect(a.reload.status).to eq("backlog")
      expect(order(project)).to eq([a, b])
    end

    it "answers 400 for a request with no status, target or side" do
      user, project, (a, b) = seed
      login_as(user)

      patch(issue_position_path(a))

      expect(response).to have_http_status(:bad_request)
      expect(a.reload.status).to eq("backlog")
      expect(order(project)).to eq([a, b])
    end

    it "redirects a signed-out status change and changes nothing" do
      _user, project, (a, b) = seed

      patch(issue_position_path(a), params: {status: "done"})

      expect(response).to redirect_to(new_session_path)
      expect(a.reload.status).to eq("backlog")
      expect(order(project)).to eq([a, b])
    end

    it "redirects a signed-out visitor to sign in and changes nothing" do
      _user, project, (a, b) = seed

      patch(issue_position_path(a), params: {target_id: b.id, side: "after"})

      expect(response).to redirect_to(new_session_path)
      expect(order(project)).to eq([a, b])
    end

    it "answers 422 for a target in another project of mine" do
      user, project, (a, b) = seed
      other = create(:issues_project, user:)
      target = create(:issue, user:, project: other)
      login_as(user)

      patch(
        issue_position_path(a),
        params: {target_id: target.id, side: "after"}
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(order(project)).to eq([a, b])
      expect(target.reload.position).to eq(0)
      expect(live_updates(user)).to be_empty
    end

    it "answers 404 for another user's issue" do
      user, project, (a, b) = seed
      theirs = create(:issue)
      login_as(user)

      patch(
        issue_position_path(theirs),
        params: {target_id: b.id, side: "after"}
      )

      expect(response).to have_http_status(:not_found)
      expect(order(project)).to eq([a, b])
      expect(theirs.reload.position).to eq(0)
    end

    it "answers 404 for another user's target" do
      user, project, (a, b) = seed
      theirs = create(:issue)
      login_as(user)

      patch(
        issue_position_path(a),
        params: {target_id: theirs.id, side: "after"}
      )

      expect(response).to have_http_status(:not_found)
      expect(order(project)).to eq([a, b])
    end

    it "answers 422 for a side that is not before or after" do
      user, project, (a, b) = seed
      login_as(user)

      patch(issue_position_path(a), params: {target_id: b.id, side: "beside"})

      expect(response).to have_http_status(:unprocessable_content)
      expect(order(project)).to eq([a, b])
    end

    it "answers 422 for the issue itself as target" do
      user, project, (a, b) = seed
      login_as(user)

      patch(issue_position_path(a), params: {target_id: a.id, side: "after"})

      expect(response).to have_http_status(:unprocessable_content)
      expect(order(project)).to eq([a, b])
    end

    it "answers 400 for a missing side" do
      user, project, (a, b) = seed
      login_as(user)

      patch(issue_position_path(a), params: {target_id: b.id})

      expect(response).to have_http_status(:bad_request)
      expect(order(project)).to eq([a, b])
    end

    it "answers 400 for a missing target" do
      user, project, (a, b) = seed
      login_as(user)

      patch(issue_position_path(a), params: {side: "after"})

      expect(response).to have_http_status(:bad_request)
      expect(order(project)).to eq([a, b])
    end

    it "answers 400 for a side that is an array" do
      user, project, (a, b) = seed
      login_as(user)

      patch(
        issue_position_path(a), params: {target_id: b.id, side: %w[after]}
      )

      expect(response).to have_http_status(:bad_request)
      expect(order(project)).to eq([a, b])
    end

    it "answers 400 for a JSON null side" do
      user, project, (a, b) = seed
      login_as(user)

      patch(
        issue_position_path(a),
        params: {target_id: b.id, side: nil}.to_json,
        headers: {"CONTENT_TYPE" => "application/json"}
      )

      expect(response).to have_http_status(:bad_request)
      expect(order(project)).to eq([a, b])
    end

    it "answers 404 for an issue that does not exist" do
      user, _project, (a, *) = seed(issues_count: 1)
      login_as(user)

      patch(issue_position_path(0), params: {target_id: a.id, side: "after"})

      expect(response).to have_http_status(:not_found)
    end
  end

  describe "activity entries" do
    def entries(issue)
      issue.activity_entries.map { [it.kind, it.from_value, it.to_value] }
    end

    it "writes a status entry for a drag to another column" do
      user, _project, (a, b) = seed
      login_as(user)

      patch(
        issue_position_path(a),
        params: {target_id: b.id, side: "before", status: "in_progress"}
      )

      expect(response).to have_http_status(:no_content)
      expect(entries(a)).to eq(
        [["status_changed", "Backlog", "In Progress"]]
      )
      expect(b.activity_entries).to be_empty
      append = timeline_appends(user).sole
      expect(append["target"]).to eq(Issues::TimelineComponent.list_id(a))
      expect(append.card).to have_css(
        "li#activity_entry_#{a.activity_entries.sole.id}",
        text: "In Progress"
      )
    end

    it "writes a status entry for a drop on an empty column" do
      user, _project, (a, b) = seed
      login_as(user)

      patch(issue_position_path(a), params: {status: "done"})

      expect(response).to have_http_status(:no_content)
      expect(entries(a)).to eq([["status_changed", "Backlog", "Done"]])
      expect(b.activity_entries).to be_empty
    end

    it "writes nothing for a drag inside one column" do
      user, _project, (a, b) = seed
      login_as(user)

      patch(issue_position_path(a), params: {target_id: b.id, side: "after"})

      expect(response).to have_http_status(:no_content)
      expect(a.activity_entries).to be_empty
      expect(live_update_actions(user)).to eq(LiveUpdates::ALL_ACTIONS)
    end

    it "writes nothing for a drag that keeps the same status" do
      user, _project, (a, b) = seed
      login_as(user)

      patch(
        issue_position_path(a),
        params: {target_id: b.id, side: "after", status: "backlog"}
      )

      expect(response).to have_http_status(:no_content)
      expect(a.activity_entries).to be_empty
    end

    it "writes nothing for a rejected move" do
      user, _project, (a, b) = seed
      login_as(user)

      patch(
        issue_position_path(a),
        params: {target_id: b.id, side: "sideways", status: "done"}
      )

      expect(response).to have_http_status(:unprocessable_content)
      expect(a.reload.status).to eq("backlog")
      expect(a.activity_entries).to be_empty
    end
  end
end
